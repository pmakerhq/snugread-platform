class ApplicationController < ActionController::Base
  include Localization
  include Pagy::Method
  before_action :require_setup
  include Authentication
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  private
    # A fresh instance has no user: everything leads to the first-run setup.
    def require_setup
      redirect_to setup_path if User.none?
    end

    def render_not_found
      render file: Rails.public_path.join("404.html"), status: :not_found, layout: false
    end
end
