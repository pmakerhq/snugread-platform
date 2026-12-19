class ProblemFilesController < ApplicationController
  include Pagy::Method

  before_action :require_admin
  before_action :set_libraries, only: :index
  rate_limit to: 5, within: 1.minute, only: :retry_all

  def index
    @pagy, @books = pagy(:offset, filtered.includes(:library).order(analyzed_at: :desc, id: :desc), limit: 25)
  end

  # Atomic pending switch: a book that is already queued (double click, other tab) is not enqueued twice.
  def retry
    book = Book.find(params[:id])
    BookAnalysisJob.perform_later(book) if Book.problem_files.where(id: book.id).update_all(status: "pending", updated_at: Time.current).positive?
    target = helpers.dom_id(book, :problem)
    respond_to do |format|
      format.turbo_stream do
        book.reload
        render turbo_stream: book.pending? ? turbo_stream.replace(target, renderable: ProblemFileRowComponent.new(book: book, queued: true)) : turbo_stream.remove(target)
      end
      format.html { redirect_to problem_files_path(library_id: params[:library_id].presence), notice: t(".queued") }
    end
  end

  # Batches keep memory flat with thousands of rows; the page answers as soon as the jobs are enqueued.
  def retry_all
    count = 0
    filtered.in_batches(of: 1000) do |batch|
      books = batch.to_a
      batch.update_all(status: "pending", updated_at: Time.current)
      ActiveJob.perform_all_later(books.map { |book| BookAnalysisJob.new(book) })
      count += books.size
    end
    redirect_to problem_files_path(library_id: params[:library_id].presence), notice: t(".queued", count: count)
  end

  private
    def require_admin
      head :forbidden unless Current.user.admin?
    end

    def set_libraries
      @libraries = Library.where(id: Book.problem_files.select(:library_id)).order(:name)
    end

    def filtered
      scope = Book.problem_files
      params[:library_id].present? ? scope.where(library_id: params[:library_id]) : scope
    end
end
