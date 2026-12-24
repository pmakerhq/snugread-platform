# What the user shares about one book with other readers: stopping points, and the notes they have read past. A Turbo
# Frame of the book page and of the reader panel ("reading_together_panel"). Never stored: neither by the browser nor
# with a book kept on a device, so that a note stops being there when its author withdraws it.
class ReadingTogetherController < ApplicationController
  include TogetherAnswer

  def show
    @book = Book.browsable.find(params[:book_id])
    render_together
  end
end
