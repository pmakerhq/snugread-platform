module Onboarding
  # Short welcome shown once to every signed-in user until it is completed or skipped.
  class StepsController < ApplicationController
    include Wicked::Wizard
    rescue_from Wicked::Wizard::InvalidStepError, with: :render_not_found

    skip_before_action :require_onboarding
    before_action :ensure_pending

    steps :welcome, :preferences, :done

    def show
      render_wizard
    end

    def update
      return render_not_found unless wizard_steps.include?(step)

      send(:"update_#{step}")
    end

    private
      def update_welcome
        redirect_to onboarding_path(:preferences)
      end

      def update_preferences
        if Current.user.update(params.expect(user: %i[ locale reading_theme reading_font ]))
          redirect_to onboarding_path(:done)
        else
          render :preferences, status: :unprocessable_entity
        end
      end

      def update_done
        Current.user.update!(onboarded_at: Time.current)
        redirect_to root_path
      end

      def ensure_pending
        render_not_found if Current.user.onboarded?
      end
  end
end
