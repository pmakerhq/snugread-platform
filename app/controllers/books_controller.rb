class BooksController < ApplicationController
  RELATED_LIMIT = 6

  before_action :require_admin_action, only: %i[ edit update destroy ]
  before_action :set_book, except: %i[ index edit update ]
  before_action :set_editable_book, only: %i[ edit update ]

  # The URL is the filter: plain GET params, the same results for every signed-in user.
  def index
    @filter = BookFilter.new(params)
    @pagy, @books = pagy(:offset, @filter.to_relation.with_card_data, limit: 48)
  end

  def show
    @progress = Current.user.reading_progresses.find_by(book: @book)
    @bookmarks = Current.user.bookmarks.where(book: @book).in_reading_order.to_a
    @annotations = Current.user.annotations.where(book: @book).in_reading_order.includes(:book)
  end

  def edit
    @form = Books::MetadataForm.new(@book)
    # "Edit" in the review queue: the form starts from the AI suggestion.
    @from_review = params[:suggestion].present? && Books::Review.prefill(@form, @book.ai_suggestion)
  end

  def update
    @form = Books::MetadataForm.new(@book, params.expect(book: [ :title, :sort_title, :language, :publisher, :published_on, :isbn, :description,
                                                                :series_name, :series_position, :tag_list, { unlock: [] },
                                                                { authors_attributes: [ [ :name, :role, :_destroy ] ] } ]))
    @from_review = params[:from_review].present? && @book.ai_suggestion.present?
    if @form.save
      next_page = @from_review ? reviews_path : @book
      @book.update_columns(ai_suggestion: nil) if @from_review
      redirect_to next_page, notice: t(".saved")
    else
      render :edit, status: :unprocessable_content
    end
  end

  # Moves the file to the trash; the book row stays so a restore brings its reading data back.
  def destroy
    Trash.move!(@book, by: Current.user)
    redirect_to library_path(@book.library.slug), notice: t(".trashed", title: @book.title.presence || @book.relative_path)
  rescue Trash::Refused, FileBackups::Error, SystemCallError => e
    redirect_to @book, alert: e.message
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

  # Turbo Frame content of the lazy "Duplicated pages" report (CBZ/CBR only).
  def duplicated_pages
    @flags = Books::DuplicatedPages.call([ @book ])[@book.id] || []
  end

  # The file is streamed from disk; the path must stay inside the library folder.
  def download
    path = safe_path
    return render_missing_file unless path

    send_file path, filename: File.basename(@book.relative_path), type: @book.content_type, disposition: :attachment
  end

  private
    # Any status is editable: a failed or missing book still deserves a right title.
    def set_editable_book
      @book = Book.find(params[:id])
    end

    def set_book
      @book = Book.listable.with_card_data.find(params[:id])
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
