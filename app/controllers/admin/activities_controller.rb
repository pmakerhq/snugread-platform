module Admin
  # What runs in the background, what waits and why, what failed, what finished: in plain words.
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
