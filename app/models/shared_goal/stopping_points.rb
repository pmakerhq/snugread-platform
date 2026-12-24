# Where a SharedGoal can stop: the end of a chapter of the contents, a page of a PDF or a comic, or else a share of the
# book. The end of the book is always one.
class SharedGoal::StoppingPoints
  Stop = Data.define(:percentage, :title)
  SHARES = (1..9).map { Stop.new(percentage: _1 / 10.0, title: nil) }.freeze
  LAST = Stop.new(percentage: 1.0, title: nil)

  def initialize(book)
    @book = book
  end

  # Books read by the page, and how many they have.
  def pages = (@book.page_count if !@book.reflowable? && @book.page_count.to_i > 1)

  def chapters? = to_a.any?(&:title)

  def to_a
    return [ LAST ] if pages

    @to_a ||= [ *(chapters.presence || SHARES), LAST ]
  end

  # The attributes of a goal. A percentage that is not one of the list is kept as it is.
  def find(percentage: nil, page: nil)
    return page_attributes(page.to_s.to_i) if page.present?

    percentage = percentage.to_s.to_f.clamp(0, 2).floor(4)
    { percentage:, title: to_a.find { _1.percentage == percentage }&.title }
  end

  private
    # A page outside the book is refused by the validation of the percentage.
    def page_attributes(page)
      return { percentage: 0 } unless pages && page.between?(1, pages)
      return { percentage: 1, page: } if page == pages

      # The measure of each reader: a PDF starts at 0 on its first page, a comic counts the pages read.
      share = @book.comic? ? page.fdiv(pages) : (page - 1).fdiv(pages - 1)
      { percentage: [ share.floor(4), 0.0001 ].max, page: }
    end

    # A chapter ends where the next one of the contents starts. Files without a title belong to the chapter before.
    def chapters
      return [] unless @book.reflowable?

      titled = @book.sections.pluck(:title, :start_fraction).select { |title, _| title.present? }
      titled.each_cons(2).filter_map { |(title, start), (_, finish)| Stop.new(percentage: finish.floor(4), title:) if finish > start }
        .select { _1.percentage.between?(0.0001, 0.9999) }.uniq(&:percentage)
    end
end
