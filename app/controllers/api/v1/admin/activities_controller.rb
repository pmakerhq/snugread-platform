module Api
  module V1
    module Admin
      # Same lists as the Activity page. Job labels follow the language of the account.
      class ActivitiesController < BaseController
        around_action { |_, action| I18n.with_locale(Current.user.locale || I18n.default_locale, &action) }

        def show
          @attention = Attention.counts
          return unless (@available = BackgroundJob.available?)

          @running = BackgroundJob.running
          @waiting = BackgroundJob.waiting
          @scheduled = BackgroundJob.scheduled
          @failed = BackgroundJob.failed
          @finished = BackgroundJob.finished
        end
      end
    end
  end
end
