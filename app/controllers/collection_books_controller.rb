# Nested under the owner's collection, so another user's collection is a 404 here too.
class CollectionBooksController < ApplicationController
  before_action :set_collection

  # Adding a book already in the collection is not an error.
  def create
    @book = Book.browsable.find(params[:book_id])
    @collection.add(@book)
    respond_to do |format|
      format.turbo_stream
      format.html { redirect_back_or_to book_path(@book) }
    end
  end

  # :id is the book id. Works for removed books too, so a hidden row can still be dropped.
  def destroy
    @book = @collection.books.find(params[:id])
    @collection.collection_books.find_by!(book: @book).destroy
    @collection.reload
    respond_to do |format|
      format.turbo_stream
      format.html { redirect_back_or_to collection_path(@collection) }
    end
  end

  private
    def set_collection
      @collection = Current.user.collections.find(params[:collection_id])
    end
end
