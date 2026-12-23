module Api
  module V1
    module Admin
      # The web hides its admin pages behind a 404; the API is documented, so members get a plain 403.
      class BaseController < V1::BaseController
        before_action :require_admin

        private
          def require_admin
            forbidden "Administrators only" unless Current.user.admin?
          end
      end
    end
  end
end
