module Books
  # The metadata edit form: plain values in, Book#assign_metadata(source: "user") out. It quacks like an
  # Extractors::Result for the fields it edits, so the same locking and precedence rules apply.
  class MetadataForm
    include ActiveModel::Model
    include ActiveModel::Attributes

    # MARC relator codes the extractors produce, plus the plain author role.
    ROLES = %w[ author edt trl ill aui wpr pfr ann ].freeze

    attribute :title, :string
    attribute :sort_title, :string
    attribute :language, :string
    attribute :publisher, :string
    attribute :published_on, :string
    attribute :isbn, :string
    attribute :description, :string
    attribute :series_name, :string
    attribute :series_position, :string
    attribute :tag_list, :string
    attribute :authors, default: -> { [] }
    attribute :unlock, default: -> { [] }

    attr_reader :book

    # Same field names in the DOM and the error summary anchors as the book itself.
    def self.model_name = ActiveModel::Name.new(self, nil, "Book")

    def initialize(book, params = nil)
      @book = book
      @tag_names = book.tags.map(&:name)
      super(params ? normalize(params) : defaults)
    end

    def save
      return false unless valid?

      book.transaction do
        book.unlock_metadata(unlock)
        book.assign_metadata(self, source: "user")
      end
      enqueue_organize_for_authors
      true
    rescue ActiveRecord::RecordInvalid
      book.errors.each { |error| errors.add(error.attribute, error.message) }
      book.reload
      false
    end

    validate :date_and_position_are_well_formed

    # Extractors::Result interface (assign_metadata).
    def isbn = Isbn.normalize(super) || super.presence
    def series = series_name.presence
    # No series, no position; "1,5" is read as 1.5.
    def series_position = (super&.tr(",", ".") if series)
    # A tag may contain a comma, so the list is only split once it was edited.
    def subjects = @subjects || (tag_list == @tag_names.join(", ") ? @tag_names : clean_tags(tag_list.to_s.split(",")))
    # Whole names, for callers that do not go through the text field.
    def subjects=(names)
      @subjects = clean_tags(names)
    end
    def cover = nil
    def keeps_cover? = true # the cover has its own forms
    def page_count = nil

    def locked?(field) = book.locked_fields.include?(field.to_s)

    private
      def clean_tags(names) = names.map { _1.to_s.squish }.compact_blank.uniq { Tag.normalize(_1) }

      def defaults
        { title: book.title, sort_title: book.sort_title, language: book.language, publisher: book.publisher,
          published_on: book.published_on&.iso8601, isbn: book.isbn, description: book.description,
          series_name: book.series&.name, series_position: book.series_position_label, tag_list: @tag_names.join(", "),
          authors: book.book_authors.includes(:author).map { { name: _1.author.name, role: _1.role } } }
      end

      # Authors arrive as nested attributes keyed by row id; the submitted order is the display order.
      def normalize(params)
        attributes = params.to_h.symbolize_keys
        rows = attributes.delete(:authors_attributes)&.values || []
        attributes.merge(authors: rows.filter_map { |row| { name: row["name"].to_s.squish, role: row["role"].presence || "author" } if row["name"].to_s.squish.present? },
                         unlock: Array(attributes[:unlock]).compact_blank)
      end

      def date_and_position_are_well_formed
        errors.add(:published_on, :invalid) if published_on.present? && !iso_date?(published_on)
        errors.add(:series_position, :not_a_number) if series_name.present? && series_position.present? && !series_position.match?(/\A\d+(\.\d+)?\z/)
      end

      def iso_date?(text)
        Date.iso8601(text)
        true
      rescue Date::Error
        false
      end

      # A layout change by authors alone leaves no changed column for Book's own trigger.
      def enqueue_organize_for_authors
        return if book.defer_organize
        return unless book.metadata_changes.include?("authors") && !book.saved_changes.keys.intersect?(Book::LAYOUT_COLUMNS)

        BookOrganizeJob.perform_later(book) if book.organizable?
      end
  end
end
