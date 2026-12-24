# The "Reading together" block of a book, and where the forms in it lead.
module TogetherAnswer
  extend ActiveSupport::Concern
  include SharingName

  included do
    before_action :no_store
    helper_method :together_panel?
  end

  private
    def together_panel? = turbo_frame_request_id == "reading_together_panel"

    def render_together(status: :ok)
      @goals = SharedGoal.visible_to(Current.user).where(book: @book).for_display
      @notes = SharedNotes.new(book: @book, user: Current.user).to_a
      @progress = Current.user.reading_progresses.find_by(book: @book)
      render "reading_together/show", status:
    end

    # Back in the frame, or on the page the form was on.
    def back_to(book)
      turbo_frame_request? ? redirect_to(book_reading_together_path(book), status: :see_other) : redirect_back_or_to(book_path(book), status: :see_other)
    end
end
