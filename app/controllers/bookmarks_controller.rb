# The current user's bookmarks of one book. Every lookup goes through Current.user, so another user's
# bookmark is a 404.
class BookmarksController < ApplicationController
  include OfflineWrites

  before_action :set_book
  before_action :set_bookmark, only: %i[ edit update destroy ]

  rescue_from ActionDispatch::Http::Parameters::ParseError, ClientTimes::Invalid do
    head :unprocessable_content
  end

  def index
    render Bookmarks::ListComponent.new(book: @book, bookmarks: bookmarks)
  end

  # Called by the reader (JSON, app/javascript/offline) with the current locator. A second bookmark on the same page is not
  # created.
  def create
    locator = params[:locator]
    locator = locator.to_unsafe_h if locator.is_a?(ActionController::Parameters)
    @bookmark = Bookmark.place!(user: Current.user, book: @book, locator: locator, label: params[:label], uuid: params[:uuid],
      created_at: client_time(params[:created_at], @book))
    respond_to do |format|
      format.turbo_stream { render_list }
      format.json { head :created }
      format.html { redirect_to book_path(@book) }
    end
  rescue ActiveRecord::RecordInvalid
    head :unprocessable_content
  end

  def edit
    render Bookmarks::ItemComponent.new(bookmark: @bookmark, book: @book, editing: true)
  end

  # A blank label restores the default one.
  def update
    if @bookmark.update(label: params.expect(bookmark: [ :label ])[:label])
      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.replace(@bookmark, Bookmarks::ItemComponent.new(bookmark: @bookmark, book: @book)) }
        format.html { redirect_to book_path(@book) }
      end
    else
      render Bookmarks::ItemComponent.new(bookmark: @bookmark, book: @book, editing: true), status: :unprocessable_content
    end
  end

  def destroy
    @bookmark.destroy
    respond_to do |format|
      format.turbo_stream { render_list }
      format.json { head :no_content }
      format.html { redirect_back_or_to book_path(@book), status: :see_other }
    end
  end

  private
    def set_book
      @book = Book.browsable.find(params[:book_id])
    end

    def set_bookmark
      @bookmark = Current.user.bookmarks.where(book: @book).find_by_reference!(params[:id])
    end

    def bookmarks
      Current.user.bookmarks.where(book: @book).in_reading_order.to_a
    end

    def render_list
      render turbo_stream: turbo_stream.replace("bookmarks", Bookmarks::ListComponent.new(book: @book, bookmarks: bookmarks))
    end
end
