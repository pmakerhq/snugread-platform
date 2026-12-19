class BooksController < ApplicationController
  RELATED_LIMIT = 6

  before_action :set_book

  def show
  end

  # Turbo Frame content for the lazy "More in this series" / "More by this author" sections.
  def related
    @kind = params[:kind]
    scope = case @kind
    when "series" then @book.series && @book.series.books.browsable.where.not(id: @book.id).in_series_order
    when "author" then (author = @book.authors.first) && author.browsable_books.where.not(id: @book.id).sorted_by("title")
    else raise ActionController::BadRequest, "unknown kind"
    end
    @books = scope ? scope.with_card_data.limit(RELATED_LIMIT).to_a : []
  end

  # The file is streamed from disk; the path must stay inside the library folder.
  def download
    path = safe_path
    return render_missing_file unless path

    send_file path, filename: File.basename(@book.relative_path), type: @book.content_type, disposition: :attachment
  end

  private
    def set_book
      @book = Book.browsable.with_card_data.find(params[:id])
    end

    def safe_path
      root = File.expand_path(@book.library.path)
      path = File.expand_path(@book.relative_path, root)
      path if path.start_with?(File.join(root, "")) && File.file?(path)
    end

    def render_missing_file
      flash.now[:alert] = t("books.show.file_missing")
      render :show, status: :not_found
    end
end
