# A whitelisted, typed description of a book list: filters plus a sort. Built from request params
# (the URL is the filter) or from a SavedFilter; anything unknown or invalid is dropped, never raised.
# The read status is per user: to_relation takes the user it is evaluated for.
class BookFilter
  include ActiveModel::Model
  include ActiveModel::Attributes

  SORTS = %w[ title author series added reading_time published pages size ].freeze
  DIRECTIONS = %w[ asc desc ].freeze
  LENGTHS = %w[ short medium long ].freeze
  YEARS = (1..9999)
  DEFAULT_SORT = "title"
  ARRAY_KEYS = %w[ library_ids formats ].freeze
  KEYS = (ARRAY_KEYS + %w[ author_id series_id tag_id language length status has_cover added_since added_until
                          published_from published_to sort direction ]).freeze

  SERIES_NAME = "COALESCE((SELECT series.sort_name FROM series WHERE series.id = books.series_id), '~') COLLATE NOCASE".freeze
  AUTHOR_NAME = "COALESCE((SELECT authors.sort_name FROM book_authors JOIN authors ON authors.id = book_authors.author_id " \
                "WHERE book_authors.book_id = books.id ORDER BY book_authors.position LIMIT 1), '~') COLLATE NOCASE".freeze
  VOLUME_ORDER = "books.series_position IS NULL, books.series_position, books.sort_title COLLATE NOCASE, books.id".freeze
  SERIES_ORDER = "#{SERIES_NAME}, #{VOLUME_ORDER}".freeze

  # Static SQL only, %<dir>s is replaced by "ASC" or "DESC" from DIRECTIONS.
  ORDERS = {
    # lower() orders like COLLATE NOCASE and matches the index_books_on_*title_order indexes.
    "title" => "lower(books.sort_title) %<dir>s, books.id %<dir>s",
    "author" => "#{AUTHOR_NAME} %<dir>s, books.sort_title, books.id",
    "series" => "#{SERIES_NAME} %<dir>s, #{VOLUME_ORDER}",
    "added" => "books.created_at %<dir>s, books.id %<dir>s",
    "reading_time" => "books.estimated_reading_minutes IS NULL, books.estimated_reading_minutes %<dir>s, books.id",
    "published" => "books.published_on IS NULL, books.published_on %<dir>s, books.id",
    "pages" => "books.page_count IS NULL, books.page_count %<dir>s, books.id",
    "size" => "books.file_size %<dir>s, books.id"
  }.freeze

  attribute :library_ids, default: -> { [] }
  attribute :author_id, :integer
  attribute :series_id, :integer
  attribute :tag_id, :integer
  attribute :language, :string
  attribute :formats, default: -> { [] }
  attribute :length, :string
  attribute :status, :string
  attribute :has_cover
  attribute :added_since, :date
  attribute :added_until, :date
  attribute :published_from
  attribute :published_to
  attribute :sort, :string
  attribute :direction, :string

  def initialize(attributes = {})
    super(self.class.sanitize(attributes))
  end

  # Raw input (request params, JSON) reduced to known keys with scalar or array-of-scalar values.
  def self.sanitize(attributes)
    hash = attributes.respond_to?(:to_unsafe_h) ? attributes.to_unsafe_h : attributes
    return {} unless hash.is_a?(Hash)

    hash.stringify_keys.slice(*KEYS).filter_map do |key, value|
      value = Array.wrap(value).select { |item| scalar?(item) } if ARRAY_KEYS.include?(key)
      [ key, value ] if ARRAY_KEYS.include?(key) || scalar?(value)
    end.to_h
  end

  # Keys whose given value is invalid, so was dropped or altered. The web ignores them, the API refuses them.
  def self.rejected_keys(attributes)
    given = attributes.respond_to?(:to_unsafe_h) ? attributes.to_unsafe_h : attributes
    filter = new(attributes)
    given.stringify_keys.slice(*KEYS).compact_blank.reject { |key, value|
      Array.wrap(value).compact_blank.map(&:to_s).uniq == Array.wrap(filter.public_send(key)).map(&:to_s)
    }.keys
  end

  def self.scalar?(value) = [ String, Numeric, true, false, nil ].any? { |type| type === value }

  def library_ids=(value)
    super(Array.wrap(value).filter_map { |id| Integer(id.to_s, 10, exception: false) }.uniq)
  end

  def formats=(value)
    super(Array.wrap(value).map(&:to_s).select { |format| Book.formats.key?(format) }.uniq)
  end

  def length=(value)
    super(value.presence_in(LENGTHS))
  end

  def sort=(value)
    super(value.presence_in(SORTS))
  end

  def direction=(value)
    super(value.presence_in(DIRECTIONS))
  end

  def status=(value)
    super(value.presence_in(ReadStatusFilter::FILTERS))
  end

  def language=(value)
    super(value.to_s.strip.first(20).presence)
  end

  def has_cover=(value)
    super({ "1" => true, "true" => true, "0" => false, "false" => false }[value.to_s])
  end

  def published_from=(value)
    super(year(value))
  end

  def published_to=(value)
    super(year(value))
  end

  def effective_sort = sort || DEFAULT_SORT
  def effective_direction = direction || (effective_sort == "added" ? "desc" : "asc")

  # Only what differs from the defaults: this is the URL and what a saved filter stores.
  def to_params
    {
      "library_ids" => library_ids.presence, "author_id" => author_id, "series_id" => series_id, "tag_id" => tag_id, "language" => language,
      "formats" => formats.presence, "length" => length, "status" => status, "has_cover" => (has_cover.nil? ? nil : (has_cover ? "1" : "0")),
      "added_since" => added_since&.iso8601, "added_until" => added_until&.iso8601,
      "published_from" => published_from, "published_to" => published_to, "sort" => (sort if sort != DEFAULT_SORT),
      "direction" => (direction if direction != (sort == "added" ? "desc" : "asc"))
    }.compact
  end

  # Whether any filter (not the sort) is set.
  def filtered? = to_params.except("sort", "direction").any?

  def to_relation(user = Current.user)
    # Failed books show (with their Failed pill) unless a read status is asked: they cannot be read.
    relation = status ? Book.browsable : Book.listable
    relation = relation.where(library_id: library_ids) if library_ids.any?
    relation = relation.where(id: BookAuthor.where(author_id: author_id).select(:book_id)) if author_id
    relation = relation.where(series_id: series_id) if series_id
    relation = relation.where(id: BookTag.where(tag_id: tag_id).select(:book_id)) if tag_id
    relation = relation.where(language: language) if language
    relation = relation.where(format: formats) if formats.any?
    relation = relation.merge(Book.public_send(length)) if length
    relation = relation.with_read_status(user, status) if status
    relation = relation.where.associated(:cover_attachment) if has_cover == true
    relation = relation.where.missing(:cover_attachment) if has_cover == false
    relation = relation.where(created_at: added_since.beginning_of_day..) if added_since
    relation = relation.where(created_at: ..added_until.end_of_day) if added_until
    relation = relation.where(published_on: Date.new(published_from)..) if published_from
    relation = relation.where(published_on: ..Date.new(published_to, 12, 31)) if published_to
    relation.reorder(Arel.sql(format(ORDERS.fetch(effective_sort), dir: effective_direction.upcase)))
  end

  # True when a library, author, series or tag in the filter was deleted since it was saved.
  def stale?
    (library_ids.any? && Library.where(id: library_ids).count < library_ids.size) ||
      (author_id && !Author.exists?(author_id)) || (series_id && !Series.exists?(series_id)) ||
      (tag_id && !Tag.exists?(tag_id))
  end

  private
    def year(value)
      Integer(value.to_s, 10, exception: false).presence_in(YEARS)
    end
end
