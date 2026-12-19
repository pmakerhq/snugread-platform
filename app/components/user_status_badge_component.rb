class UserStatusBadgeComponent < ApplicationComponent
  def initialize(user:)
    @user = user
  end

  def call
    if @user.active?
      tag.span(safe_join([ sr_icon("check-circle"), t("user_status.active") ]), class: "sr-pill sr-pill--success")
    else
      tag.span(safe_join([ sr_icon("no-symbol"), t("user_status.disabled") ]), class: "sr-pill sr-pill--danger")
    end
  end
end
