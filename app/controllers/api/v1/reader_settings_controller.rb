module Api
  module V1
    class ReaderSettingsController < BaseController
      def show
      end

      # Generated clients send null for the fields they leave out, so null means unchanged.
      def update
        Current.user.update!(params.permit(*User::READER_DEFAULTS.keys).compact)
        render :show
      end
    end
  end
end
