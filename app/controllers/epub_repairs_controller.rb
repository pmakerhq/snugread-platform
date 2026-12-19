class EpubRepairsController < Admin::BaseController
  before_action :set_libraries, only: :index

  def index
    scope = EpubRepair.includes(book: :library).recent
    scope = scope.where(status: params[:status]) if EpubRepair::STATUSES.include?(params[:status])
    scope = scope.where(books: { library_id: params[:library_id] }).references(:book) if params[:library_id].present?
    @pagy, @repairs = pagy(:offset, scope, limit: 25)
  end

  def show
    @repair = EpubRepair.includes(:file_backup, book: :library).find(params[:id])
  end

  private
    def set_libraries
      @libraries = Library.where(id: Book.where(id: EpubRepair.select(:book_id)).select(:library_id)).order(:name)
    end
end
