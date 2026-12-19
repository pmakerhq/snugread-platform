class MyBooksController < ApplicationController
  TABS = %w[ to_read reading read ].freeze

  def index
    @status = params[:status].to_s.presence_in(TABS) || "reading"
    books = Book.browsable.with_card_data.with_read_status(Current.user, @status).reorder("read_statuses.updated_at DESC, books.id DESC")
    @pagy, @books = pagy(:offset, books, limit: 48)
  end
end
