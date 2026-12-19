module Api
  module V1
    class MeController < BaseController
      def show
        @user = Current.user
      end
    end
  end
end
