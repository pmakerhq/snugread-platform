module Api
  module V1
    class MeController < BaseController
      AUTOMATIC_LOCALE = "auto".freeze

      def show
      end

      # Generated clients send null for the fields they leave out, so null means unchanged and "auto" clears the choice.
      def update
        changes = params.permit(:locale, :name).to_h.compact
        changes[:locale] = nil if changes[:locale] == AUTOMATIC_LOCALE
        Current.user.update!(changes) if changes.any?
        # Answered in the new language.
        switch_locale { render :show }
      end
    end
  end
end
