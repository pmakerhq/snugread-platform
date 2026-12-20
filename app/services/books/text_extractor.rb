require "zip"

module Books
  # Plain body text of a book, yielded chunk by chunk (EPUB spine document, PDF page) so callers can stop
  # early. Pure: never touches the database or writes next to the book. A missing, unreadable, encrypted
  # or image-only file yields nothing, so search falls back to metadata. Comics yield nothing; so do DRM protected and HUFF/CDIC compressed MOBI/AZW3. Non-content EPUB spine items (nav, linear="no") are skipped. Shared with the page count / reading time feature.
  module TextExtractor
    MAX_ENTRY_BYTES = 20.megabytes
    XML_OPTIONS = Nokogiri::XML::ParseOptions::RECOVER | Nokogiri::XML::ParseOptions::NONET

    module_function

    # edges: only the first and last `edges` pages of a PDF are read (other formats yield every chunk).
    def each_chunk(book, edges: nil, &block)
      return enum_for(:each_chunk, book, edges:) unless block

      case book.format
      when "epub" then epub(book.absolute_path, &block)
      when "pdf" then pdf(book.absolute_path, edges:, &block)
      when "mobi", "azw3" then mobi(book.absolute_path, &block)
      end
    rescue Errno::ENOENT, Errno::EACCES
      nil
    rescue StandardError => e
      raise if e.is_a?(Errno::EBUSY) || e.is_a?(SQLite3::BusyException)

      Rails.logger.warn("Text extraction failed for book #{book.id}: #{e.class}: #{e.message.truncate(200)}")
    end

    def epub(path)
      Zip::File.open(path) do |zip|
        next if encrypted?(zip)

        opf_path = xml(zip, "META-INF/container.xml")&.at_xpath("//*[local-name()='rootfile']/@full-path")&.value or next
        opf = xml(zip, opf_path) or next
        items = opf.xpath("//*[local-name()='manifest']/*[local-name()='item']").index_by { _1["id"] }
        base = File.dirname(opf_path)
        opf.xpath("//*[local-name()='spine']/*[local-name()='itemref']").each do |ref|
          item = items[ref["idref"]] or next
          next if ref["linear"] == "no" || item["properties"].to_s.split.include?("nav")

          href = item["href"]
          name = Pathname.new(File.join(base, URI.decode_www_form_component(href.split("#").first.to_s.gsub("+", "%2B")))).cleanpath.to_s
          bytes = read(zip, name) or next
          # An image-only document yields "" so callers can still count spine items.
          yield Extractors.plain_text(bytes.force_encoding(Encoding::UTF_8)).to_s
        end
      end
    end

    # One chunk: tags and words can straddle text records. DRM and HUFF/CDIC yield nothing.
    def mobi(path)
      File.open(path, "rb") do |file|
        db = Extractors::Mobi::PalmDb.new(file)
        header = Extractors::Mobi::Header.new(db.record_zero)
        yield Extractors.plain_text(Extractors::Mobi::Text.new(db, header).html).to_s
      end
    rescue Extractors::Mobi::Text::Unsupported
      nil
    end

    # Any encrypted resource except font obfuscation means DRM: metadata only.
    def encrypted?(zip)
      doc = xml(zip, "META-INF/encryption.xml") or return false
      doc.xpath("//*[local-name()='EncryptedData']").any? do |data|
        uri = data.at_xpath(".//*[local-name()='CipherReference']/@URI")&.value.to_s
        !uri.match?(/\.(otf|ttf|woff2?)\z/i)
      end
    end

    # A broken cross-reference table stops pdf-reader at open: Poppler's pdftotext rebuilds it
    # (see Extractors::Pdf) and separates pages with form feeds.
    def pdf(path, edges: nil, &block)
      reader = begin
        PDF::Reader.new(path)
      rescue PDF::Reader::MalformedPDFError
        return pdftotext(path, &block)
      end
      count = reader.page_count
      numbers = edges ? ((1..[ edges, count ].min).to_a | ([ count - edges + 1, 1 ].max..count).to_a) : 1..count
      numbers.each { |number| (text = Extractors.clean(reader.page(number).text)) && yield(text) }
    end

    def pdftotext(path)
      out, _err, status = Extractors::Pdf.run("pdftotext", "-enc", "UTF-8", path, "-", timeout: 120)
      return unless status&.success?

      out.force_encoding("UTF-8").scrub.split("\f").each { |page| (text = Extractors.clean(page)) && yield(text) }
    end

    def xml(zip, name)
      bytes = read(zip, name) or return
      Nokogiri::XML(bytes, nil, nil, XML_OPTIONS)
    end

    # Entry bytes, nil when absent, escaping the archive or larger than the cap (zip bomb guard).
    def read(zip, name)
      return if name.start_with?("/") || name.split("/").include?("..")

      entry = zip.find_entry(name)
      return if entry.nil? || entry.size > MAX_ENTRY_BYTES

      entry.get_input_stream.read(MAX_ENTRY_BYTES + 1)&.then { _1.bytesize > MAX_ENTRY_BYTES ? nil : _1 }
    end
  end
end
