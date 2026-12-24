# The audiobook of a book anyone may read. Shared by the web reader and the API.
module AudiobookReading
  include RangeFileSending

  private

  def set_book
    @book = Book.browsable.find(params[:book_id])
  end

  def set_audiobook
    set_book
    @audiobook = Audiobook.find_by!(book: @book)
  end

  def audiobook_changed?
    stale?(etag: [ @audiobook, @audiobook.alignment, @book.search_indexed_at ])
  end

  # The path comes from the record, never from the request. False when there is no such file.
  def send_track
    number = params[:number].to_i
    path = @audiobook.track_path(number)
    return false unless path

    # The browser asks for hundreds of ranges of a file that does not change: a changed one has another address.
    expires_in 1.day
    send_range_file path, type: @audiobook.content_type(number), disposition: "inline"
    true
  end
end
