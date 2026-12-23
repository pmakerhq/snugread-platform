module BookFiltersHelper
  Chip = Struct.new(:label, :remove_params, keyword_init: true)

  # One removable chip per active filter; each removes its own params from the URL.
  def filter_chips(filter)
    params = filter.to_params
    chips = []
    chips << chip(:library, Library.where(id: filter.library_ids).order(:name).pluck(:name), params, "library_ids") if filter.library_ids.any?
    chips << chip(:author, Author.find_by(id: filter.author_id)&.name, params, "author_id") if filter.author_id
    chips << chip(:series, Series.find_by(id: filter.series_id)&.name, params, "series_id") if filter.series_id
    chips << chip(:tag, Tag.find_by(id: filter.tag_id)&.name, params, "tag_id") if filter.tag_id
    chips << chip(:language, filter.language, params, "language") if filter.language
    chips << chip(:formats, filter.formats.map(&:upcase), params, "formats") if filter.formats.any?
    chips << chip(:length, (t("books.index.lengths.#{filter.length}") if filter.length), params, "length") if filter.length
    chips << chip(:status, t("read_status.filter.#{filter.status}"), params, "status") if filter.status
    chips << chip(:has_cover, t("books.index.cover_#{filter.has_cover ? "with" : "without"}"), params, "has_cover") unless filter.has_cover.nil?
    chips << chip(:added_since, (l(filter.added_since, format: :long) if filter.added_since), params, "added_since") if filter.added_since
    chips << chip(:added_until, l(filter.added_until, format: :long), params, "added_until") if filter.added_until
    chips << chip(:published_from, filter.published_from, params, "published_from") if filter.published_from
    chips << chip(:published_to, filter.published_to, params, "published_to") if filter.published_to
    chips
  end

  def sort_options
    BookFilter::SORTS.map { |key| [ t("books.index.sorts.#{key}"), key ] }
  end

  # Authors, series and tags with the most browsable books (the full list would be thousands of options).
  def common_authors(selected_id)
    ids = BookAuthor.where(book_id: Book.browsable.select(:id)).group(:author_id).order(Arel.sql("COUNT(DISTINCT book_id) DESC")).limit(50).pluck(:author_id)
    Author.where(id: ids | [ selected_id ].compact).order(Arel.sql("sort_name COLLATE NOCASE")).pluck(:name, :id)
  end

  def common_series(selected_id)
    ids = Book.browsable.where.not(series_id: nil).group(:series_id).order(Arel.sql("COUNT(*) DESC")).limit(50).pluck(:series_id)
    Series.where(id: ids | [ selected_id ].compact).order(Arel.sql("sort_name COLLATE NOCASE")).pluck(:name, :id)
  end

  def common_tags(selected_id)
    ids = BookTag.where(book_id: Book.browsable.select(:id)).group(:tag_id).order(Arel.sql("COUNT(*) DESC")).limit(50).pluck(:tag_id)
    Tag.where(id: ids | [ selected_id ].compact).order(:normalized_name).pluck(:name, :id)
  end

  def languages
    Book.browsable.where.not(language: [ nil, "" ]).distinct.order(:language).pluck(:language)
  end

  private
    def chip(field, value, params, key)
      value = Array(value).to_sentence.presence || t("books.index.unknown_value")
      Chip.new(label: t("books.index.chips.#{field}", value: value), remove_params: params.except(key))
    end
end
