class SeriesController < ApplicationController
  include ReadStatusFilter

  def index
    @pagy, @series = pagy(:offset, Series.browsable.order(Arel.sql("sort_name COLLATE NOCASE, id")), limit: 48)
    @counts = Series.book_counts(@series.map(&:id))
    @covers = Series.first_volumes(@series.map(&:id)).with_card_data.index_by(&:series_id)
  end

  # Turbo Frame content of the lazy "Duplicated pages by volume" report.
  def duplicated_pages
    @series = Series.find(params[:id])
    @books = @series.books.browsable.where(format: %w[ cbz cbr ]).to_a
    @flags = Books::DuplicatedPages.call(@books)
  end

  def show
    @series = Series.find(params[:id])
    books = @series.books.browsable.with_card_data.in_series_order
    raise ActiveRecord::RecordNotFound unless books.exists?

    @comic = books.exists?(format: %w[ cbz cbr ])
    @pagy, @books = pagy(:offset, filter_by_read_status(books), limit: 48)
  end
end
