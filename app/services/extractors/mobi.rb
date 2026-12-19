module Extractors
  # Reads title, authors, publisher, identifiers and cover from the EXTH records of a MOBI or AZW3
  # (KF8) file, without converting it. Only the PalmDB record table, record 0 and the cover record
  # are read. Combined MOBI+KF8 files carry the same metadata in record 0, so the KF8 section is
  # not parsed. DRM is reported, never removed.
  #
  # ponytail: no maintained Ruby gem reads MOBI/EXTH, hence the small in-house reader (stdlib only).
  class Mobi
    MAX_COVER_BYTES = 10.megabytes
    COVER_TYPES = { "image/jpeg" => "jpg", "image/png" => "png", "image/gif" => "gif" }.freeze

    def self.call(path) = new(path).call

    def initialize(path)
      @path = path.to_s
    end

    def call
      File.open(@path, "rb") do |file|
        @db = PalmDb.new(file)
        @header = Header.new(@db.record_zero)
        raise DrmProtected.new if @header.drm?

        build_result
      end
    end

    private

    def build_result
      Result.new(
        title: title,
        authors: authors,
        language: Extractors.language(text(524)) || @header.locale_language,
        publisher: Extractors.clean(text(101)),
        published_on: Extractors.date(text(106)),
        isbn: @header.texts(104).lazy.filter_map { Isbn.normalize(_1) }.first,
        description: Extractors.plain_text(text(103)),
        subjects: @header.texts(105).filter_map { Extractors.clean(_1) }.uniq(&:downcase),
        cover: cover
      )
    end

    def text(type) = @header.texts(type).first

    def title
      Extractors.clean(text(503)) || Extractors.clean(@header.full_name) || Extractors.clean(@header.decode(@db.name))
    end

    def authors
      @header.texts(100).filter_map { Extractors.clean(_1) }.uniq(&:downcase).map do |name|
        { name: SortName.display_person(name), sort_name: SortName.person(name), role: "author" }
      end
    end

    # EXTH 201 (cover) then 202 (thumbnail), both relative to the first image record.
    def cover
      return if @header.first_image == Header::NONE

      [ 201, 202 ].filter_map { @header.integer(_1) }.uniq.each do |offset|
        next if offset == Header::NONE

        index = @header.first_image + offset
        size = @db.record_size(index)
        next if size.nil? || size > MAX_COVER_BYTES

        bytes = @db.record(index)
        type = Marcel::MimeType.for(StringIO.new(bytes))
        return { io: StringIO.new(bytes), filename: "cover.#{COVER_TYPES[type]}", content_type: type } if COVER_TYPES.key?(type)
      end
      nil
    end
  end
end
