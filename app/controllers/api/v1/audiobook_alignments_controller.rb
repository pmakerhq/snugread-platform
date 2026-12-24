module Api
  module V1
    # Matching an audiobook sentence by sentence (AudiobookAlignment): admins start it and stop it.
    class AudiobookAlignmentsController < BaseController
      include AudiobookReading

      before_action :require_admin
      before_action :set_audiobook

      def create
        return unprocessable I18n.t("audiobooks.errors.transcription_off") unless Setting.transcription?
        return unprocessable I18n.t("audiobooks.errors.not_ready") unless @audiobook.ready?

        AudiobookAlignment.start(@audiobook)
        @audiobook.reload
        render "api/v1/audiobooks/show", status: :accepted
      end

      def destroy
        @audiobook.alignment&.stop
        head :no_content
      end
    end
  end
end
