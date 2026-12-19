class ApplicationComponent < ViewComponent::Base
  delegate :sr_icon, to: :helpers
end
