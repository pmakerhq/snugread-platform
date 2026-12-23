module Sr
  # Header indicator of the background work: "Analyzing 37 of 100 books" or the jobs that run, with a
  # popover listing what runs and what failed. Renders only a polite status region when idle, so a screen reader hears one
  # message when work starts and not one per book.
  class ActivityIndicatorComponent < ApplicationComponent
    def initialize(activity:, admin: false)
      @activity = activity
      @admin = admin
    end

    private
      attr_reader :activity

      def admin? = @admin

      def status_message = activity.analyzing? ? t("sr.activity_indicator_component.working") : t("sr.activity_indicator_component.working_jobs")

      def jobs_count = activity.work.sum(&:count)

      # A bulk change running alone tells how many books are done.
      def bulk_progress = (activity.work.first.progress if activity.work.one?)

      def summary
        if activity.analyzing? then t("sr.activity_indicator_component.summary", done: activity.done, total: activity.total)
        elsif bulk_progress then "#{activity.work.first.label} (#{progress(*bulk_progress)})"
        elsif jobs_count == 1 then activity.work.first.label
        else t("sr.activity_indicator_component.jobs", count: jobs_count)
        end
      end

      def short
        return progress(activity.done, activity.total) if activity.analyzing?

        bulk_progress ? progress(*bulk_progress) : jobs_count
      end

      def progress(done, total) = t("sr.activity_indicator_component.short", done:, total:)

      def title_of(book) = book.title.presence || File.basename(book.relative_path, ".*")
  end
end
