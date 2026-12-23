require "stringio"

module Extractors
  # Shared logic of CBZ and CBR: page list, ComicInfo.xml and cover. Subclasses only provide
  # `list` (names of all file entries) and `read(name, max)` (bytes of one entry, TooLarge past max).
  # The archive is hostile: nothing is extracted to disk, only single entries are read in memory.
  class ComicArchive
    MAX_ENTRY_BYTES = 100.megabytes
    MAX_ENTRIES = 10_000
    MAX_XML_BYTES = 2.megabytes
    IMAGE_ENTRY = /\.(?:jpe?g|png|gif|webp|avif)\z/i
    IMAGE_TYPES = %w[image/jpeg image/png image/gif image/webp image/avif].freeze
    XML_OPTIONS = Nokogiri::XML::ParseOptions::NONET # no RECOVER: malformed XML raises and is ignored
    CREATORS = { "Writer" => "writer", "Penciller" => "penciller", "Inker" => "inker", "Colorist" => "colorist",
                 "Letterer" => "letterer", "CoverArtist" => "cover_artist", "Editor" => "editor" }.freeze

    class TooLarge < StandardError; end

    # Image entry names in reading order (natural sort of the full path), junk ignored.
    # Picks the archive class by content, like BookFormat.
    def self.pages(path) = self.for(path).pages

    def self.for(path) = (BookFormat.detect(path) == "cbr" ? Cbr : Cbz).new(path)

    def self.call(path) = new(path).call

    def initialize(path)
      @path = path.to_s
    end

    def pages
      @pages ||= guard do
        names = entries
        raise UnreadableFile.new(:archive_too_many_entries, max: MAX_ENTRIES) if names.size > MAX_ENTRIES

        names.select { image?(_1) }.sort_by { natural_key(_1) }
      end
    end

    # Bytes of one page entry (as listed by `pages`), capped like every other read.
    def read_page(name) = guard { read(name, MAX_ENTRY_BYTES) }

    # Raw ComicInfo.xml. Root or first level; the shallowest wins. Missing or oversized => nil.
    def comic_info_xml
      name = entries.select { !junk?(_1.b) && _1.b.split("/").size <= 2 && File.basename(_1.b).casecmp?("ComicInfo.xml") }
                 .min_by { _1.count("/") } or return
      read(name, MAX_XML_BYTES)
    rescue TooLarge
      nil
    end

    # ComicInfo `Manga`: "Yes" alone does not say which way the pages turn.
    def right_to_left? = guard { comic_info&.then { field(_1, "Manga") }.to_s.casecmp?("YesAndRightToLeft") }

    def call
      guard do
        raise UnreadableFile.new(:archive_no_images) if pages.empty?

        info = comic_info
        Result.new(**metadata(info), page_count: pages.size, cover: cover(info))
      end
    end

    private

    def list = raise(NotImplementedError)
    def read(_name, _max) = raise(NotImplementedError)
    def entries = @entries ||= list

    def guard
      yield
    rescue TooLarge => e
      raise UnreadableFile.new(:entry_too_large, name: e.message)
    end

    # -- pages --------------------------------------------------------------------------------

    def image?(name)
      raw = name.b
      raw.match?(IMAGE_ENTRY) && !junk?(raw)
    end

    def junk?(raw)
      parts = raw.split("/")
      raw.start_with?("__MACOSX/") || parts.any? { _1.start_with?(".") } || parts.last.to_s.casecmp?("Thumbs.db")
    end

    # "page2" before "page10": digit runs compare as numbers, the rest case-insensitively.
    def natural_key(name)
      [ name.scrub.downcase.scan(/\d+|\D+/).map { _1.match?(/\A\d/) ? [ 0, _1.to_i, "" ] : [ 1, 0, _1 ] }, name.b ]
    end

    # -- ComicInfo.xml ------------------------------------------------------------------------

    # Malformed => nil too (pages and cover still work).
    def comic_info
      xml = comic_info_xml or return
      doc = Nokogiri::XML(xml.sub(/\A\xEF\xBB\xBF/n, ""), nil, nil, XML_OPTIONS).tap(&:remove_namespaces!)
      doc.root if doc.root&.name == "ComicInfo"
    rescue Nokogiri::XML::SyntaxError
      nil
    end

    def metadata(info)
      return {} unless info

      series = field(info, "Series")
      position = position_of(field(info, "Number") || field(info, "Volume"))
      {
        title: field(info, "Title") || (series && [ series, position && "##{format_position(position)}" ].compact.join(" ")),
        authors: authors_of(info), series:, series_position: position,
        language: Extractors.language(field(info, "LanguageISO")),
        publisher: field(info, "Publisher"),
        published_on: published_on(info),
        isbn: Isbn.normalize(field(info, "GTIN")),
        description: Extractors.plain_text(info.at_xpath("Summary")&.text),
        subjects: list_of(info, "Genre", "Tags").uniq(&:downcase)
      }
    end

    def field(info, name) = Extractors.clean(info.at_xpath(name)&.text)

    def list_of(info, *names)
      names.flat_map { field(info, _1).to_s.split(",") }.filter_map { Extractors.clean(_1) }
    end

    def authors_of(info)
      CREATORS.flat_map do |element, role|
        list_of(info, element).map { |name| { name:, sort_name: SortName.person(name), role: } }
      end.uniq
    end

    def position_of(text)
      value = BigDecimal(text.to_s, exception: false)
      value if value && !value.negative?
    end

    def format_position(value) = value.frac.zero? ? value.to_i : value.to_s("F")

    def published_on(info)
      year = field(info, "Year") or return
      Extractors.date(format("%<y>04d-%<m>02d-%<d>02d", y: year.to_i, m: field(info, "Month").to_i.clamp(1, 12), d: field(info, "Day").to_i.clamp(1, 31)))
    end

    # -- cover --------------------------------------------------------------------------------

    def cover(info)
      name = pages[front_cover_index(info)] || pages.first
      bytes = read(name, MAX_ENTRY_BYTES)
      type = Marcel::MimeType.for(StringIO.new(bytes))
      { io: StringIO.new(bytes), filename: File.basename(name.scrub), content_type: type } if IMAGE_TYPES.include?(type)
    end

    # Pages/Page[@Type="FrontCover"]/@Image is an index into the page list; out of range => first page.
    def front_cover_index(info)
      index = info&.xpath("Pages/Page[@Type='FrontCover']/@Image")&.first&.value
      Integer(index.to_s, 10, exception: false)&.then { _1 if _1.between?(0, pages.size - 1) } || 0
    end
  end
end
