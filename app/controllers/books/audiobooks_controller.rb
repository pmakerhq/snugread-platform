module Books
  # The audiobook read along with a book: what the reader plays (JSON), and where admins choose it.
  class AudiobooksController < ApplicationController
    include AudiobookReading

    before_action :require_admin_action, except: :show
    before_action :set_book, except: :show
    before_action :set_audiobook, only: :show

    def show
      render formats: :json if audiobook_changed?
    end

    def new
      return redirect_to @book unless @book.reflowable?

      found = Audiobook.attachable.includes(:library).matching(params[:q])
      @likely = params[:q].blank? ? Audiobook.likely_for(@book) : []
      @pagy, @audiobooks = pagy(:offset, found.where.not(id: @likely).order(Arel.sql("LOWER(COALESCE(title, relative_path))"), :id), limit: 30)
    end

    def create
      Audiobook.attachable.find(params.expect(:audiobook_id)).attach!(@book)
      redirect_to @book, notice: t(".attached"), status: :see_other
    end

    def destroy
      @book.audiobook&.detach!
      redirect_to @book, notice: t(".detached"), status: :see_other
    end
  end
end
