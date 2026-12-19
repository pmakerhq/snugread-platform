module Books
  # The original book file, inline, with Range support. Shared by the web readers.
  # The path comes from the Book record, never from request parameters.
  class FilesController < ApplicationController
    include RangeFileSending

    def show
      book = Book.browsable.find(params[:book_id])
      path = book.readable_path
      return head :not_found unless path

      send_range_file path, type: book.content_type, disposition: "inline"
    end
  end
end
