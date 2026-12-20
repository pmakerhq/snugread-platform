class ApplicationController < ActionController::Base
  include Localization
  include Pagy::Method
  before_action :require_setup
  include Authentication
  before_action :require_onboarding
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern
  rescue_from(Pagy::RangeError) { |error| redirect_to url_for(request.query_parameters.merge(page: error.pagy.last)) }

  private
    # A fresh instance has no user: everything leads to the first-run setup.
    def require_setup
      redirect_to setup_resume_path if User.none?
    end

    # Every user sees the welcome once; it can be skipped.
    def require_onboarding
      redirect_to onboarding_path(:welcome) if request.get? && Current.user && !Current.user.onboarded?
    end

    # Admin-only actions answer members with 403 (the page itself is not hidden, its action is refused).
    def require_admin_action
      head :forbidden unless Current.user.admin?
    end

    def render_not_found
      render file: Rails.public_path.join("404.html"), status: :not_found, layout: false
    end
end
