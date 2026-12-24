# The highlights and notes of one user, all of them or those of a book, or those holding some words. Books that were
# removed or whose file is gone are included: what the reader wrote stays theirs until the book is deleted for good.
class HighlightSearch
  MAX_QUERY_LENGTH = 200

  attr_reader :query, :book_id

  def initialize(user, query: nil, book_id: nil)
    @user = user
    @query = query.to_s.squish.first(MAX_QUERY_LENGTH)
    @book_id = book_id.to_s.presence
  end

  def filtered? = query.present? || book_id.present?

  # Grouped by book, the last highlighted book first, each in reading order.
  def relation
    matches.order(Arel.sql("MAX(annotations.created_at) OVER (PARTITION BY annotations.book_id) DESC, annotations.book_id")).in_reading_order
  end

  # By title, so that a new highlight does not move the rest of an export kept somewhere.
  def by_title
    matches.joins(:book).order(Arel.sql("lower(books.sort_title), books.id")).in_reading_order.preload(book: :authors)
  end

  # { book id => number of highlights found }
  def counts(book_ids) = matches.where(book_id: book_ids).group(:book_id).count

  # See AnnotationSearchEntry.marked; empty without words to look for.
  def marked(annotations) = expression ? AnnotationSearchEntry.marked(annotations.map(&:id), expression) : {}

  # Every book with a highlight of the user, for the filter.
  def books = Book.where(id: @user.annotations.select(:book_id)).order(Arel.sql("lower(books.sort_title), books.id"))

  private
    def expression
      return @expression if defined?(@expression)

      @expression = Search::Query.new(query).to_fts
    end

    def matches
      scope = @user.annotations
      scope = scope.where(book_id: book_id) if book_id
      return scope if query.blank?

      # Nothing but punctuation finds nothing.
      expression ? AnnotationSearchEntry.matching(scope, expression) : scope.none
    end
end
