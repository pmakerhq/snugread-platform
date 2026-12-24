module Books
  # Matching an audiobook sentence by sentence (AudiobookAlignment): admins start it and stop it.
  class AudiobookAlignmentsController < ApplicationController
    include AudiobookReading

    before_action :require_admin_action
    before_action :set_audiobook

    def create
      return head :unprocessable_content unless Setting.transcription? && @audiobook.ready?

      AudiobookAlignment.start(@audiobook)
      redirect_to @book, status: :see_other
    end

    def destroy
      @audiobook.alignment&.stop
      redirect_to @book, status: :see_other
    end
  end
end
