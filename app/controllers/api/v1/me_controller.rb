module Api
  module V1
    class MeController < BaseController
      AUTOMATIC_LOCALE = "auto".freeze

      def show
      end

      # Generated clients send null for the fields they leave out, so null means unchanged and "auto" clears the choice.
      def update
        locale = params.permit(:locale)[:locale]
        Current.user.update!(locale: (locale unless locale == AUTOMATIC_LOCALE)) unless locale.nil?
        # Answered in the new language.
        switch_locale { render :show }
      end
    end
  end
end
