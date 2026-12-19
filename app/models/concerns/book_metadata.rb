# Persists an Extractors::Result on a book, field by field, with source precedence:
# user (locked) > file > open_library / google_books > path. A lower source never overwrites a field
# set by a higher one, a source may refresh its own values, fields listed in locked_fields are never
# touched, and only the "user" source can clear a field.
module BookMetadata
  extend ActiveSupport::Concern

  SOURCE_RANKS = { "user" => 4, "file" => 3, "open_library" => 2, "google_books" => 2, "path" => 1 }.freeze
  SCALAR_FIELDS = %w[title language publisher published_on isbn description page_count series_position].freeze

  def assign_metadata(result, source:)
    source = source.to_s
    rank = SOURCE_RANKS.fetch(source)
    sources = metadata_sources.dup

    transaction do
      writable = ->(field, value) do
        next false if locked_fields.include?(field)
        next false if value.blank? && source != "user"
        next false if SOURCE_RANKS.fetch(sources[field].to_s, 0) > rank

        sources[field] = source
        true
      end

      SCALAR_FIELDS.each { |field| self[field] = result.public_send(field) if writable.(field, result.public_send(field)) }
      self.sort_title = SortName.title(title) if sources["title"] == source && title.present?
      assign_authors(result.authors) if writable.("authors", result.authors)
      self.series = result.series.present? ? Series.for_name(result.series, sort_name: SortName.title(result.series)) : nil if writable.("series", result.series)
      self.tags = result.subjects.map { Tag.for_name(_1) }.uniq if writable.("tags", result.subjects)
      assign_cover(result.cover) if writable.("cover", result.cover)

      self.metadata_sources = sources
      save!
    end
    # An analysis reindexes once it finishes; any other source (user edit, enrichment) reindexes now.
    SearchIndexJob.perform_later(id) unless analyzing
    self
  end

  private

  def assign_authors(entries)
    wanted = entries.map { |entry| [ Author.for_name(entry[:name], sort_name: entry[:sort_name].presence), entry[:role].presence || "author" ] }.uniq
    return if book_authors.reload.map { [ _1.author, _1.role ] } == wanted

    book_authors.destroy_all
    wanted.each_with_index { |(author, role), position| book_authors.create!(author:, role:, position:) }
    authors.reset
  end

  # Re-attached only when the bytes changed: ActiveStorage checksums are base64 MD5.
  def assign_cover(cover)
    return cover_attachment&.purge if cover.blank?

    io = cover[:io]
    io.rewind
    return if self.cover.attached? && self.cover.blob.checksum == Digest::MD5.base64digest(io.read)

    io.rewind
    self.cover.attach(io:, filename: cover[:filename], content_type: cover[:content_type])
  end
end
