require "zip"

module Comics
  # Writes a book's metadata into the ComicInfo.xml of a CBZ (created at the root when missing).
  # The source is copied to `target` and only that entry is replaced; other ComicInfo elements stay.
  # Values go in through Nokogiri node APIs only. CBR is never written: RAR archives can only be
  # created by the proprietary rar tool.
  class ComicInfoWriter
    FIELDS = %w[ title authors series series_position language publisher published_on description tags isbn ].freeze
    ELEMENTS = Extractors::ComicArchive::CREATORS.invert.merge("author" => "Writer").freeze
    SIMPLE = { "title" => "Title", "language" => "LanguageISO", "publisher" => "Publisher",
               "description" => "Summary", "isbn" => "GTIN" }.freeze

    def self.fields_for(book) = book.write_back_fields & FIELDS

    def self.call(source, target, book, fields: fields_for(book))
      FileUtils.cp(source, target)
      Zip::File.open(target) do |zip|
        name = zip.entries.map(&:name).find { File.basename(_1).casecmp?("ComicInfo.xml") && _1.count("/") <= 1 } || "ComicInfo.xml"
        doc = (Nokogiri::XML(zip.read(name), nil, nil, Extractors::ComicArchive::XML_OPTIONS) if zip.find_entry(name))
        doc = Nokogiri::XML(%(<?xml version="1.0" encoding="utf-8"?><ComicInfo/>)) unless doc&.root&.name == "ComicInfo"
        new(doc, book).apply(fields)
        zip.remove(name) if zip.find_entry(name)
        zip.get_output_stream(name) { _1.write(doc.to_xml(encoding: "UTF-8")) }
      end
    end

    # Fields whose value in the file differs from the book. Comic credits carry roles the book may
    # not (a provider says "author"), so authors compare by name.
    def self.pending(path, book, fields: fields_for(book))
      wanted = fields
      result = Extractors::Cbz.call(path)
      differing = Epub::MetadataWriter.mismatches(result, book, wanted - %w[ authors ])
      names = ->(list) { list.map { Author.normalize(_1) }.to_set }
      differing << "authors" if wanted.include?("authors") && names.(result.authors.map { _1[:name] }) != names.(book.authors.reload.map(&:name))
      differing
    ensure
      result&.cover&.fetch(:io)&.close
    end

    def initialize(doc, book)
      @doc = doc
      @root = doc.root
      @book = book
    end

    def apply(fields)
      SIMPLE.each { |field, element| set(element, @book.public_send(field)) if fields.include?(field) }
      set("Series", @book.series&.name) if fields.include?("series")
      set("Number", @book.series_position_label) if fields.include?("series_position")
      write_authors if fields.include?("authors")
      write_date if fields.include?("published_on")
      return unless fields.include?("tags")

      set("Genre", nil)
      set("Tags", @book.tags.reload.map(&:name).join(", "))
    end

    private

    # One element, created at the end when missing; blank removes it.
    def set(element, value)
      nodes = @root.xpath(element)
      if value.blank?
        nodes.each(&:remove)
      else
        node = nodes.first || @root.add_child(@doc.create_element(element))
        node.content = value.to_s
        nodes.drop(1).each(&:remove)
      end
    end

    def write_authors
      credits = @book.book_authors.reload.includes(:author).group_by { ELEMENTS.fetch(_1.role, "Writer") }
      ELEMENTS.values.uniq.each { |element| set(element, credits[element]&.map { _1.author.name }&.join(", ")) }
    end

    def write_date
      date = @book.published_on
      set("Year", date&.year)
      set("Month", date&.month)
      set("Day", date&.day)
    end
  end
end
