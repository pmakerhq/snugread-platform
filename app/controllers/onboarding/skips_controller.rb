module Onboarding
  class SkipsController < ApplicationController
    skip_before_action :require_onboarding

    def create
      Current.user.update!(onboarded_at: Time.current) unless Current.user.onboarded?
      redirect_to root_path
    end
  end
end
