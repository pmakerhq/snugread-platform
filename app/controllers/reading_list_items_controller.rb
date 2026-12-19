# Nested under the owner's reading list, so another user's list is a 404 here too.
class ReadingListItemsController < ApplicationController
  before_action :set_reading_list

  # Appends at the end. A book already in the list is left where it is.
  def create
    @book = Book.browsable.find(params[:book_id])
    @item = @reading_list.add(@book)
    respond_to do |format|
      format.turbo_stream
      format.html { redirect_back_or_to book_path(@book) }
    end
  end

  # position is 1-based; the gem clamps it into 1..n and keeps positions contiguous.
  def update
    @item = @reading_list.reading_list_items.find(params[:id])
    @item.update!(position: Integer(params.expect(:position), exception: false) || @item.position)
    @reading_list.reload
    respond_to do |format|
      format.turbo_stream
      format.html { redirect_to reading_list_path(@reading_list) }
    end
  end

  def destroy
    @item = @reading_list.reading_list_items.find(params[:id])
    @book = @item.book
    @item.destroy
    @reading_list.reload
    respond_to do |format|
      format.turbo_stream
      format.html { redirect_back_or_to reading_list_path(@reading_list) }
    end
  end

  private
    def set_reading_list
      @reading_list = Current.user.reading_lists.find(params[:reading_list_id])
    end
end
