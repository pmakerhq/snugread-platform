module Api
  module V1
    class ErrorsController < BaseController
      skip_before_action :authenticate

      def not_found
        render_error :not_found, "not_found", I18n.t("api.errors.unknown_route")
      end
    end
  end
end
