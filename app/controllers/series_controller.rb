class SeriesController < ApplicationController
  def index
    @pagy, @series = pagy(:offset, Series.browsable.order(Arel.sql("sort_name COLLATE NOCASE, id")), limit: 48)
    @counts = Series.book_counts(@series.map(&:id))
    @covers = Book.browsable.where(series_id: @series.map(&:id)).in_series_order.with_card_data.group_by(&:series_id).transform_values(&:first)
  end

  # Turbo Frame content of the lazy "Duplicated pages by volume" report.
  def duplicated_pages
    @series = Series.find(params[:id])
    @books = @series.books.browsable.where(format: %w[ cbz cbr ]).to_a
    @flags = Books::DuplicatedPages.call(@books)
  end

  def show
    @series = Series.find(params[:id])
    @books = @series.books.browsable.with_card_data.in_series_order.to_a
    raise ActiveRecord::RecordNotFound if @books.empty?
  end
end
