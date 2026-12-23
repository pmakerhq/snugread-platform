module Api
  module V1
    module Admin
      # Same lists as the Activity page.
      class ActivitiesController < BaseController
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
