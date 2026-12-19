module Books
  # Pages of comic books worth knowing about: repeated inside their archive, or sitting among the
  # first or last 3 pages of a volume and shared with at least 3 volumes of the series (credits, ads).
  # Returns { book_id => [Flag, ...] } ordered by page; books without flags are absent.
  class DuplicatedPages
    EDGE = 3

    # volumes: number of volumes sharing the page (nil when it is not recurring in the series).
    Flag = Data.define(:position, :repeated, :volumes)

    def self.call(books) = new(books).call

    def initialize(books)
      @books = books.to_a
    end

    def call
      ids = @books.map(&:id)
      recurring = @books.filter_map(&:series_id).uniq.index_with { ComicPage.recurring_in_series(_1) }
      series_of = @books.to_h { [ _1.id, _1.series_id ] }
      last = ComicPage.where(book_id: ids).group(:book_id).maximum(:position)
      hashes = recurring.values.flat_map(&:keys)

      ComicPage.where(book_id: ids, uniform: false).where("repeated_in_book = ? OR dhash IN (?)", true, hashes.presence || [ "" ])
               .order(:book_id, :position).each_with_object({}) do |page, flags|
        volumes = recurring.dig(series_of[page.book_id], page.dhash)
        volumes = nil unless volumes && (page.position <= EDGE || page.position > last[page.book_id] - EDGE)
        next unless page.repeated_in_book || volumes

        (flags[page.book_id] ||= []) << Flag.new(page.position, page.repeated_in_book, volumes)
      end
    end
  end
end
