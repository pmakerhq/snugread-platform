class ProblemFilesController < ApplicationController
  include Pagy::Method

  before_action :require_admin
  before_action :set_libraries, only: :index
  rate_limit to: 5, within: 1.minute, only: :retry_all

  def index
    @pagy, @books = pagy(:offset, filtered.includes(:library).order(analyzed_at: :desc, id: :desc), limit: 25)
  end

  def retry
    book = Book.find(params[:id])
    book.retry_analysis
    target = helpers.dom_id(book, :problem)
    respond_to do |format|
      format.turbo_stream do
        book.reload
        render turbo_stream: book.pending? ? turbo_stream.replace(target, renderable: ProblemFileRowComponent.new(book: book, queued: true)) : turbo_stream.remove(target)
      end
      format.html { redirect_to problem_files_path(library_id: params[:library_id].presence), notice: t(".queued") }
    end
  end

  def retry_all
    count = filtered.retry_analyses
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
