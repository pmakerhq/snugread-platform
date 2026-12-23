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

    @pagy, books = pagy(:offset, filter_by_read_status(scope).grouped_by_series, limit: 48)

    in_series, @standalone = books.partition(&:series)
    @series_groups = in_series.group_by(&:series).to_a
  end
end
