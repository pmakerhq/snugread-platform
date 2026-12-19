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

    books = filter_by_read_status(scope).to_a

    in_series, @standalone = books.partition(&:series)
    @series_groups = in_series.group_by(&:series).sort_by { |series, _| series.sort_name.downcase }
    @standalone = @standalone.sort_by { |book| book.sort_title.to_s.downcase }
  end
end
