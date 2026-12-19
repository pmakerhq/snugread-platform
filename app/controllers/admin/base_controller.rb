module Admin
  class BaseController < ApplicationController
    before_action :require_admin

    private
      # Members get a 404 so admin pages are not revealed.
      def require_admin
        render_not_found unless Current.user.admin?
      end
  end
end
