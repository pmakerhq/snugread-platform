require "zip"

module Books
  # Plain body text of a book, yielded chunk by chunk (EPUB spine document, PDF page) so callers can stop
  # early. Pure: never touches the database or writes next to the book. A missing, unreadable, encrypted
  # or image-only file yields nothing, so search falls back to metadata. Comics yield nothing; so do DRM protected and HUFF/CDIC compressed MOBI/AZW3. Non-content EPUB spine items (nav, linear="no") are skipped. Shared with the page count / reading time feature.
  # each_section gives the same text cut and measured the way the web reader does it (see BookSection).
  module TextExtractor
    MAX_ENTRY_BYTES = 20.megabytes
    XML_OPTIONS = Nokogiri::XML::ParseOptions::RECOVER | Nokogiri::XML::ParseOptions::NONET

    # href: as in the reader's locator ("OEBPS/ch1.xhtml", "section/3", "page=12"). size: weight of the section
    # in the reader's totalProgression, 0 when the reader does not count it. text: nil when there is none to read.
    Section = Data.define(:href, :title, :size, :text)

    module_function

    # edges: only the first and last `edges` pages of a PDF are read (other formats yield every chunk).
    def each_chunk(book, edges: nil, &block)
      return enum_for(:each_chunk, book, edges:) unless block

      reading(book) do
        case book.format
        when "epub" then epub_sections(book.absolute_path) { _1.text && yield(_1.text) }
        when "pdf" then pdf(book.absolute_path, edges:) { _1 && yield(_1) }
        when "mobi", "azw3" then mobi(book.absolute_path, &block)
        end
      end
    end

    # Every section in the reader's order and numbering, those without text included. A failure half way
    # raises nothing but may leave the list short: the reader's positions then no longer match, and
    # Books::ReadText returns less.
    def each_section(book, &block)
      return enum_for(:each_section, book) unless block

      reading(book) do
        case book.format
        when "epub" then epub_sections(book.absolute_path, &block)
        when "pdf" then pdf_sections(book.absolute_path, &block)
        when "mobi", "azw3" then mobi_sections(book.absolute_path, &block)
        end
      end
    end

    # Bytes of one document of an EPUB, nil when the file or the document cannot be read.
    def epub_document(book, name)
      reading(book) { Zip::File.open(book.absolute_path) { |zip| read(zip, name) } }
    end

    def reading(book)
      yield
    rescue Errno::ENOENT, Errno::EACCES
      nil
    rescue StandardError => e
      raise if e.is_a?(Errno::EBUSY) || e.is_a?(SQLite3::BusyException)

      Rails.logger.warn("Text extraction failed for book #{book.id}: #{e.class}: #{e.message.truncate(200)}")
      nil
    end

    # foliate-js weighs a spine document by its uncompressed size, and linear="no" documents not at all.
    def epub_sections(path)
      Zip::File.open(path) do |zip|
        next if encrypted?(zip)

        opf_path = xml(zip, "META-INF/container.xml")&.at_xpath("//*[local-name()='rootfile']/@full-path")&.value or next
        opf = xml(zip, opf_path) or next
        items = opf.xpath("//*[local-name()='manifest']/*[local-name()='item']").index_by { _1["id"] }
        base = File.dirname(opf_path)
        titles = epub_titles(zip, opf, items, base)
        opf.xpath("//*[local-name()='spine']/*[local-name()='itemref']").each do |ref|
          item = items[ref["idref"]] or next
          name = resolve(base, item["href"])
          linear = ref["linear"] != "no"
          bytes = read(zip, name) if linear && !item["properties"].to_s.split.include?("nav")
          # An image-only document yields "" so callers can still count spine items.
          text = Extractors.plain_text(bytes.force_encoding(Encoding::UTF_8)).to_s if bytes
          yield Section.new(href: name, title: titles[name], size: linear ? entry(zip, name)&.size.to_i : 0, text:)
        end
      end
    end

    # Archive path => first label of the table of contents pointing to it.
    def epub_titles(zip, opf, items, base)
      epub_contents(zip, opf, items, base).each_with_object({}) { |(path, _, label), found| found[path] ||= label }
    end

    # The table of contents in order, one level: [ archive path, fragment, label ] (EPUB 3 nav, else EPUB 2 NCX).
    def epub_contents(zip, opf, items, base)
      nav = items.values.find { _1["properties"].to_s.split.include?("nav") }
      ncx = items[opf.at_xpath("//*[local-name()='spine']/@toc")&.value] || items.values.find { _1["media-type"] == "application/x-dtbncx+xml" }
      [ [ nav, "//*[local-name()='nav'][@*[local-name()='type']='toc']//*[local-name()='a'][@href]", "@href", "." ],
        [ ncx, "//*[local-name()='navPoint']", "*[local-name()='content']/@src", "*[local-name()='navLabel']" ] ].each do |item, entries, href, label|
        name = resolve(base, item["href"]) if item
        contents = (xml(zip, name) if name)&.xpath(entries)&.filter_map do |entry|
          target = entry.at_xpath(href)&.value.presence or next
          [ resolve(File.dirname(name), target), target.split("#", 2)[1].presence, Extractors.clean(entry.at_xpath(label)&.text)&.truncate(255) ]
        end
        return contents if contents.present?
      end
      []
    end

    # The table of contents of an EPUB, each entry with how far into its document it points: [ href, share, label ].
    # The share counts letters, as the reader's own script does: spaces differ between the two.
    def epub_places(book)
      reading(book) do
        Zip::File.open(book.absolute_path) do |zip|
          opf_path = xml(zip, "META-INF/container.xml")&.at_xpath("//*[local-name()='rootfile']/@full-path")&.value or next
          opf = xml(zip, opf_path) or next
          items = opf.xpath("//*[local-name()='manifest']/*[local-name()='item']").index_by { _1["id"] }
          epub_contents(zip, opf, items, File.dirname(opf_path)).group_by(&:first).flat_map do |path, entries|
            shares = entries.any?(&:second) ? fragment_shares(read(zip, path), entries.filter_map(&:second)) : {}
            entries.map { |_, fragment, label| [ path, shares.fetch(fragment, 0.0), label ] }
          end
        end
      end || []
    end

    def fragment_shares(html, fragments)
      body = Nokogiri::HTML5.parse(html.to_s.dup.force_encoding(Encoding::UTF_8).scrub).at_css("body") or return {}
      body.css("script,style,title").remove
      wanted = fragments.map { CGI.unescapeURIComponent(_1) }.zip(fragments).to_h
      found = {}
      letters = 0
      body.xpath(".//text() | .//*[@id or @name]").each do |node| # in document order
        if node.text? then letters += Extractors.letters(node.text).length
        elsif (fragment = wanted[node["id"] || node["name"]]) then found[fragment] ||= letters
        end
      end
      letters.zero? ? {} : found.transform_values { _1.fdiv(letters) }
    end

    # Path of an href inside the archive, without its fragment.
    def resolve(base, href)
      Pathname.new(File.join(base, URI.decode_www_form_component(href.split("#").first.to_s.gsub("+", "%2B")))).cleanpath.to_s
    end

    def mobi_sections(path)
      File.open(path, "rb") do |file|
        Extractors::Mobi::Sections.new(file).each_with_index do |(html, size), index|
          title = html[%r{<h[1-3]\b[^>]*>(.*?)</h[1-3]>}mi, 1]
          yield Section.new(href: "section/#{index}", title: Extractors.clean(Extractors.plain_text(title))&.truncate(255), size:,
                            text: (Extractors.plain_text(html).to_s if size.positive?))
        end
      end
    rescue Extractors::Mobi::Text::Unsupported
      nil
    end

    # The reader's position of page N is (N - 1) / (pages - 1): every page weighs 1, the last one 0.
    def pdf_sections(path)
      texts = enum_for(:pdf, path).to_a
      texts.each.with_index(1) { |text, number| yield Section.new(href: "page=#{number}", title: nil, size: number == texts.size ? 0 : 1, text:) }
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
    # (see Extractors::Pdf) and ends each page with a form feed. Yields nil for a page without text.
    def pdf(path, edges: nil, &block)
      reader = begin
        PDF::Reader.new(path)
      rescue PDF::Reader::MalformedPDFError
        return pdftotext(path, &block)
      end
      count = reader.page_count
      numbers = edges ? ((1..[ edges, count ].min).to_a | ([ count - edges + 1, 1 ].max..count).to_a) : 1..count
      numbers.each { |number| yield Extractors.clean(reader.page(number).text) }
    end

    def pdftotext(path)
      out, _err, status = Extractors::Pdf.run("pdftotext", "-enc", "UTF-8", path, "-", timeout: 120)
      return unless status&.success?

      out.force_encoding("UTF-8").scrub.split("\f", -1)[0...-1].each { |page| yield Extractors.clean(page) }
    end

    def xml(zip, name)
      bytes = read(zip, name) or return
      Nokogiri::XML(bytes, nil, nil, XML_OPTIONS)
    end

    # rubyzip gives entry names as binary strings, which never equal a name with accents.
    def entry(zip, name) = zip.find_entry(name.b)

    # Entry bytes, nil when absent, escaping the archive or larger than the cap (zip bomb guard).
    def read(zip, name)
      return if name.start_with?("/") || name.split("/").include?("..")

      entry = entry(zip, name)
      return if entry.nil? || entry.size > MAX_ENTRY_BYTES

      entry.get_input_stream.read(MAX_ENTRY_BYTES + 1)&.then { _1.bytesize > MAX_ENTRY_BYTES ? nil : _1 }
    end
  end
end
