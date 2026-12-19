require "zip"
require "stringio"

module Extractors
  # Reads title, authors, series, identifiers and cover from the OPF package document of an EPUB.
  # The archive is treated as hostile: entries are read in memory with a size cap, paths escaping
  # the archive are refused and XML is parsed without network access.
  #
  # ponytail: parsed with Nokogiri + rubyzip directly (epub-parser does not expose refines or
  # legacy series metas and would add a dependency); dc:contributor is ignored.
  class Epub
    MAX_TEXT_BYTES = 50.megabytes
    MAX_COVER_BYTES = 20.megabytes
    COVER_TYPES = %w[image/jpeg image/png image/gif image/webp].freeze
    OBFUSCATION = %w[http://www.idpf.org/2008/embedding http://ns.adobe.com/pdf/enc#RC].freeze
    FONT_ENTRY = /\.(otf|ttf|woff2?)\z/i
    XML_OPTIONS = Nokogiri::XML::ParseOptions::RECOVER | Nokogiri::XML::ParseOptions::NONET

    class TooLarge < StandardError; end

    def self.call(path) = new(path).call

    def initialize(path)
      @path = path.to_s
    end

    def call
      Zip::File.open(@path) do |zip|
        @zip = zip
        refuse_unsafe_entries
        refuse_drm
        @opf_path = locate_opf
        @opf = parse_xml(read(@opf_path, MAX_TEXT_BYTES))
        raise UnreadableFile.new(:invalid_package) unless @opf.root&.name == "package"

        build_result
      end
    rescue Zip::Error, EOFError, Zlib::Error
      raise UnreadableFile.new(:not_an_epub)
    rescue TooLarge => e
      raise UnreadableFile.new(:entry_too_large, name: e.message)
    end

    private

    def build_result
      metadata = @opf.at_xpath("/package/metadata") || raise(UnreadableFile.new(:invalid_package))
      series, position = series_of(metadata)
      Result.new(
        title: title_of(metadata),
        authors: authors_of(metadata),
        series:, series_position: position,
        language: Extractors.language(text_of(metadata, "language")),
        publisher: Extractors.clean(text_of(metadata, "publisher")),
        published_on: Extractors.date(date_of(metadata)),
        isbn: isbn_of(metadata),
        description: description_of(metadata),
        subjects: metadata.xpath("subject").filter_map { Extractors.clean(_1.text) }.uniq(&:downcase),
        cover: cover
      )
    end

    # -- archive ------------------------------------------------------------------------------

    def refuse_unsafe_entries
      @zip.each do |entry|
        name = entry.name
        raise UnreadableFile.new(:unsafe_entry, name: name.truncate(80)) if name.start_with?("/") || name.split(%r{[/\\]}).include?("..")
      end
    end

    # Font obfuscation is fine; any other encrypted resource means the content is DRM protected.
    def refuse_drm
      entry = @zip.find_entry("META-INF/encryption.xml") or return
      doc = parse_xml(read_entry(entry, MAX_TEXT_BYTES))
      protected = doc.xpath("//EncryptedData").any? do |data|
        algorithm = data.at_xpath("EncryptionMethod/@Algorithm")&.value
        uri = data.at_xpath("CipherData/CipherReference/@URI")&.value.to_s
        !OBFUSCATION.include?(algorithm) && !uri.match?(FONT_ENTRY)
      end
      raise DrmProtected.new if protected
    end

    # container.xml names the package; without it, the first .opf in the archive.
    def locate_opf
      container = @zip.find_entry("META-INF/container.xml")
      full_path = container && parse_xml(read_entry(container, MAX_TEXT_BYTES)).at_xpath("//rootfile/@full-path")&.value
      path = full_path.presence && find_path(full_path)
      path ||= @zip.entries.find { _1.file? && _1.name.downcase.end_with?(".opf") }&.name
      path || raise(UnreadableFile.new(container ? :missing_package : :missing_container))
    end

    def parse_xml(bytes)
      Nokogiri::XML(bytes.sub(/\A\xEF\xBB\xBF/n, ""), nil, nil, XML_OPTIONS).tap(&:remove_namespaces!)
    end

    # Entry name for an href, tolerating URL-encoded characters; nil when absent or escaping the archive.
    def find_path(href)
      [ href, URI::DEFAULT_PARSER.unescape(href) ].uniq.find { @zip.find_entry(_1)&.file? }
    end

    def read(name, max) = read_entry(@zip.find_entry(name), max)

    def read_entry(entry, max)
      data = entry.get_input_stream { |io| io.read(max + 1) } || ""
      raise TooLarge, entry.name.truncate(80) if data.bytesize > max

      data.b
    end

    # href relative to the OPF (or to another entry), resolved to an archive path.
    def resolve(href, from: @opf_path)
      href = href.to_s.sub(/[#?].*\z/m, "")
      return if href.empty? || href.match?(%r{\A[a-z][a-z0-9+.-]*:}i)

      base = Pathname(from).dirname
      joined = (href.start_with?("/") ? Pathname(href.delete_prefix("/")) : base.join(URI::DEFAULT_PARSER.unescape(href))).cleanpath.to_s
      return if joined.start_with?("..")

      find_path(joined)
    end

    # -- metadata -----------------------------------------------------------------------------

    def text_of(metadata, name) = metadata.xpath(name).map { _1.text.strip }.find(&:present?)

    # EPUB3 refinement of an element: <meta refines="#id" property="...">value</meta>.
    def refinement(node, property)
      id = node["id"].presence or return
      @opf.xpath("//meta[@refines=$refines][@property=$property]", nil, refines: "##{id}", property:).first&.text&.strip.presence
    end

    def title_of(metadata)
      titles = metadata.xpath("title").select { _1.text.strip.present? }
      main = titles.find { refinement(_1, "title-type") == "main" } || titles.first
      Extractors.clean(main&.text)
    end

    def authors_of(metadata)
      metadata.xpath("creator").filter_map do |node|
        name = Extractors.clean(node.text) or next
        role = (node["role"].presence || refinement(node, "role"))&.strip&.downcase
        file_as = Extractors.clean(node["file-as"].presence || refinement(node, "file-as"))
        { name: SortName.display_person(name), sort_name: file_as || SortName.person(name),
          role: role.in?([ nil, "", "aut" ]) ? "author" : role }
      end
    end

    # EPUB3 belongs-to-collection first, then the legacy "<prefix>:series" meta pair.
    def series_of(metadata)
      collection = metadata.xpath("meta[@property='belongs-to-collection']").find do |node|
        refinement(node, "collection-type").in?([ nil, "series" ]) && Extractors.clean(node.text)
      end
      if collection
        [ Extractors.clean(collection.text), position(refinement(collection, "group-position")) ]
      else
        name = metadata.xpath("meta[@name='series' or substring(@name, string-length(@name) - 6) = ':series']").first
        index = metadata.xpath("meta[@name='series_index' or substring(@name, string-length(@name) - 12) = ':series_index']").first
        [ Extractors.clean(name&.[]("content")), position(index&.[]("content")) ]
      end
    end

    def position(text)
      value = BigDecimal(text.to_s.strip, exception: false)
      value if value && !value.negative?
    end

    # EPUB2 prefers the publication event, EPUB3 the unrefined date.
    def date_of(metadata)
      dates = metadata.xpath("date")
      (dates.find { _1["event"] == "publication" } || dates.find { _1["event"].blank? } || dates.first)&.text
    end

    def isbn_of(metadata)
      metadata.xpath("identifier").lazy.filter_map { Isbn.normalize(_1.text) }.first
    end

    def description_of(metadata)
      node = metadata.at_xpath("description") or return
      Extractors.plain_text(node.element_children.any? ? node.inner_html : node.text)
    end

    # -- cover --------------------------------------------------------------------------------

    def cover
      cover_candidates.each do |path|
        bytes = read(path, MAX_COVER_BYTES)
        type = Marcel::MimeType.for(StringIO.new(bytes))
        return { io: StringIO.new(bytes), filename: File.basename(path), content_type: type } if COVER_TYPES.include?(type)
      rescue TooLarge
        next
      end
      nil
    end

    # Archive paths to try, best first.
    def cover_candidates
      manifest = @opf.xpath("/package/manifest/item").to_a
      by_id = manifest.index_by { _1["id"] }
      images = manifest.select { _1["media-type"].to_s.start_with?("image/") }
      cover_id = @opf.at_xpath("/package/metadata/meta[@name='cover']/@content")&.value
      declared = [
        manifest.find { _1["properties"].to_s.split.include?("cover-image") }&.[]("href"),
        by_id[cover_id]&.[]("href")
      ]
      guessed = images.select { "#{_1['id']} #{_1['href']}".match?(/cover/i) }.map { _1["href"] }
      [ *declared.compact.filter_map { resolve(_1) }, *guide_cover_paths, *guessed.filter_map { resolve(_1) } ].uniq
    end

    # <guide><reference type="cover"> is an image, or an XHTML page whose first image is the cover.
    def guide_cover_paths
      reference = @opf.at_xpath("/package/guide/reference[@type='cover']") or return []
      page = resolve(reference["href"]) or return []
      return [ page ] if page.match?(/\.(jpe?g|png|gif|webp)\z/i)

      src = parse_xml(read(page, MAX_TEXT_BYTES)).at_xpath("//img/@src | //image/@href")&.value
      [ resolve(src, from: page) ].compact
    rescue TooLarge
      []
    end
  end
end
