class ReadStatusesController < ApplicationController
  before_action :set_book

  def update
    status = params[:status].to_s
    return head :unprocessable_content unless ReadStatus.statuses.key?(status)

    respond ReadStatus.set(user: Current.user, book: @book, status:)
  end

  def destroy
    Current.user.read_statuses.where(book: @book).delete_all
    respond nil
  end

  private
    def set_book
      @book = Book.browsable.find(params[:book_id])
    end

    def respond(read_status)
      respond_to do |format|
        format.turbo_stream do
          render turbo_stream: [
            turbo_stream.replace(helpers.dom_id(@book, :read_status), Sr::ReadStatusControlComponent.new(book: @book, read_status:)),
            turbo_stream.replace(helpers.dom_id(@book, :read_badge), Sr::ReadStatusBadgeComponent.new(book: @book, read_status:, percentage: Current.user.reading_progresses.find_by(book: @book)&.percentage)),
            turbo_stream.replace(helpers.dom_id(@book, :card_menu), Sr::ReadStatusMenuComponent.new(book: @book, read_status:))
          ]
        end
        format.html { redirect_back_or_to book_path(@book) }
      end
    end
end
