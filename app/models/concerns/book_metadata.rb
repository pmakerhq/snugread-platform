# Persists an Extractors::Result on a book, field by field, with source precedence:
# user (locked) > file (and an ISBN identified from the file or its cover) > open_library / google_books / bnf > ai (unconfirmed AI
# identification) > path. A lower source never overwrites a field
# set by a higher one, a source may refresh its own values, fields listed in locked_fields are never
# touched, and only the "user" source can clear a field.
module BookMetadata
  extend ActiveSupport::Concern

  SOURCE_RANKS = { "user" => 5, "file" => 4, "open_library" => 3, "google_books" => 3, "bnf" => 3, "ai" => 2, "path" => 1,
                   "isbn_text" => 4, "isbn_barcode" => 4, "ocr" => 4, "cover_match" => 4 }.freeze
  SCALAR_FIELDS = %w[title language publisher published_on isbn description page_count series_position].freeze

  # Fields written by the last assign_metadata (callers decide what to enqueue from it).
  def metadata_changes = @metadata_changes ||= []

  # The "user" source (the edit form) writes only the fields that really changed, locks them, and
  # may clear a field; it is the only source allowed to write a locked field.
  def assign_metadata(result, source:)
    source = source.to_s
    user = source == "user"
    rank = SOURCE_RANKS.fetch(source)
    sources = metadata_sources.dup
    @metadata_changes = []
    before = history_values

    transaction do
      writable = ->(field, value, differs = true) do
        if user
          next false unless differs

          self.locked_fields = locked_fields | [ field ]
        else
          next false if locked_fields.include?(field)
          next false if value.blank?
          next false if SOURCE_RANKS.fetch(sources[field].to_s, 0) > rank
        end

        sources[field] = source
        metadata_changes << field
        true
      end

      # page_count is not editable: a form result carries none.
      (user ? SCALAR_FIELDS - %w[page_count] : SCALAR_FIELDS).each do |field|
        value = result.public_send(field).presence
        differs = user && self.class.type_for_attribute(field).cast(value) != self[field]
        self[field] = value if writable.(field, value, differs)
      end
      assign_sort_title(result, user, sources["title"] == source) { |value| writable.("sort_title", value) }
      assign_authors(result.authors) if writable.("authors", result.authors, user && author_keys(result.authors) != current_author_keys)
      if writable.("series", result.series, user && Series.normalize(result.series) != series&.normalized_name.to_s)
        self.series = result.series.present? ? Series.for_name(result.series, sort_name: SortName.title(result.series)) : nil
      end
      if writable.("tags", result.subjects, user && result.subjects.map { Tag.normalize(_1) }.to_set != tags.map(&:normalized_name).to_set)
        self.tags = result.subjects.map { Tag.for_name(_1) }.uniq
        self.updated_at = Time.current # a removed tag alone changes no column, and clients sync by updated_at
      end
      assign_cover(result.cover) if writable.("cover", result.cover, user && !result.try(:keeps_cover?) && (result.cover.present? || cover.attached?))

      self.metadata_sources = sources
      self.write_back_requested = true if user && metadata_changes.any?
      save!(context: (:user_edit if user))
    end
    record_history(before, source)
    # An analysis reindexes once it finishes; any other source (user edit, enrichment) reindexes now.
    SearchIndexJob.perform_later(id) unless analyzing
    self
  end

  # Changes made outside assign_metadata (a rejected AI suggestion) still get their history lines.
  def with_history(source, fields)
    before = history_values
    yield
    record_history(before, source, fields)
  end

  # Lets automatic sources update the fields again; the values are kept.
  def unlock_metadata(fields)
    fields = Array(fields) & locked_fields
    return if fields.empty?

    self.locked_fields = locked_fields - fields
    self.metadata_sources = metadata_sources.except(*fields)
  end

  # Cover chosen by the admin: replaces the current one and protects it from rescans.
  def replace_cover(upload)
    self.cover = upload
    lock_cover
    self.write_back_requested = true
  end

  # The cover of the book file again, in place of the admin's: the analysis reads it in the background.
  def reset_cover
    unlock_metadata("cover")
    save!
    BookAnalysisJob.perform_later(self)
  end

  def remove_cover
    lock_cover
    save!(context: :user_edit)
    cover.purge
  end

  private

  # Field values as people read them, for BookChange rows (empty for an unsaved book).
  def history_values
    return {} unless persisted?

    { "title" => title, "authors" => book_authors.reload.map { _1.author.name }.join(", "), "series" => series&.name,
      "series_position" => series_position_label, "language" => language, "publisher" => publisher,
      "published_on" => published_on&.iso8601, "isbn" => isbn, "description" => description&.truncate(500),
      "tags" => tags.reload.map(&:name).join(", ") }
  end

  # One row per field whose value really changed; a changed book is no longer verified until checked again.
  def record_history(before, source, fields = metadata_changes)
    return if before.empty?

    after = history_values
    now = Time.current
    rows = (fields & BookChange::FIELDS).filter_map do |field|
      next if before[field].to_s == after[field].to_s

      { book_id: id, field:, old_value: before[field].presence, new_value: after[field].presence, source:, created_at: now }
    end
    return if rows.empty?

    BookChange.insert_all(rows)
    update_column(:verified_at, nil) if verified_at
  end

  def lock_cover
    self.locked_fields = locked_fields | [ "cover" ]
    self.metadata_sources = metadata_sources.merge("cover" => "user")
  end

  # A user edit derives the sort title from the title, unless the sort title itself was edited.
  def assign_sort_title(result, user, title_from_source)
    edited = result.try(:sort_title).presence if user
    if edited && edited != sort_title
      self.sort_title = edited if yield(edited)
    elsif title_from_source && title.present? && locked_fields.exclude?("sort_title")
      self.sort_title = SortName.title(title)
    end
  end

  def author_keys(entries) = entries.map { [ Author.normalize(_1[:name]), _1[:role].presence || "author" ] }.uniq
  def current_author_keys = book_authors.reload.map { [ _1.author.normalized_name, _1.role ] }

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
