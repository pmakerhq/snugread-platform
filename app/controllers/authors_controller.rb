class AuthorsController < ApplicationController
  include ReadStatusFilter

  def index
    @pagy, @authors = pagy(:offset, Author.browsable.order(Arel.sql("sort_name COLLATE NOCASE, id")), limit: 48)
    @counts = Author.book_counts(@authors.map(&:id))
  end

  def show
    @author = Author.find(params[:id])
    scope = @author.browsable_books.with_card_data.in_series_order
    raise ActiveRecord::RecordNotFound unless scope.exists?

    # Series groups first, alphabetical, volumes in order; standalone books last. One order for the whole
    # result, so the groups stay contiguous across pages.
    ordered = filter_by_read_status(scope).left_joins(:series).reorder(Arel.sql(
      "series.id IS NULL, series.sort_name COLLATE NOCASE, series.id, " \
      "books.series_position IS NULL, books.series_position, books.sort_title COLLATE NOCASE, books.id"
    ))
    @pagy, books = pagy(:offset, ordered, limit: 48)

    in_series, @standalone = books.partition(&:series)
    @series_groups = in_series.group_by(&:series).to_a
  end
end
