module Books
  # Tells every open page that book state changed. Changes are batched: the first one schedules a
  # single job a second later, the ones in between ride along, so a 1,000-file import sends about one
  # refresh per second instead of one per book.
  module LiveUpdates
    STREAM = "books"
    WINDOW = 1.second
    KEY = "books/live_updates/scheduled"
    WORK_KEY = "books/live_updates/work_scheduled"
    # How often the indicator is refreshed while jobs run; also what clears it after the last one.
    WORK_INTERVAL = 3.seconds
    LISTED = 5

    # total to failures count books; work lists the other background jobs (BackgroundJob::Work).
    Activity = Data.define(:total, :done, :failed, :running, :failures, :work) do
      def analyzing? = total.positive?
      def active? = analyzing? || work.any?
    end

    class << self
      def notify
        return unless Rails.cache.write(KEY, true, unless_exist: true, expires_in: 10.seconds)

        LiveUpdatesJob.set(wait: WINDOW).perform_later
      end

      # A background job was queued or started: only the header indicator changes, pages are not refreshed.
      def work_changed(wait: WINDOW)
        return unless Rails.cache.write(WORK_KEY, true, unless_exist: true, expires_in: 10.seconds)

        LiveUpdatesJob.set(wait:).perform_later(refresh: false)
      end

      # Books still waiting or being worked on, and how many of that batch are already done. The
      # metadata lookup is not counted here: it shows as background work, like every job but the analysis.
      def activity
        busy = Book.where(removed_at: nil).where("books.status = 'pending' OR (books.activity IS NOT NULL AND books.activity != 'enriching')")
        total_busy = busy.count
        work = BackgroundJob.work.reject { it.class_name == "BookAnalysisJob" }
        return Activity.new(total: 0, done: 0, failed: 0, running: [], failures: [], work:) if total_busy.zero?

        since = busy.minimum(:updated_at)
        settled = Book.where(removed_at: nil, status: %w[ ready failed ], analyzed_at: since..)
        failures = settled.failed
        Activity.new(total: total_busy + settled.count, done: settled.count, failed: failures.count,
                     running: busy.order(Arel.sql("books.activity IS NULL"), :updated_at).limit(LISTED).to_a,
                     failures: failures.order(analyzed_at: :desc).limit(LISTED).to_a, work:)
      end

      # refresh: whether books changed, so book pages must morph too.
      def broadcast(refresh: true)
        Rails.cache.delete(refresh ? KEY : WORK_KEY)
        Turbo::StreamsChannel.broadcast_refresh_to(STREAM) if refresh
        activity = self.activity
        [ true, false ].product(I18n.available_locales).each do |admin, locale|
          html = I18n.with_locale(locale) { ApplicationController.render(Sr::ActivityIndicatorComponent.new(activity:, admin:), layout: false) }
          Turbo::StreamsChannel.broadcast_replace_to(indicator_stream(admin:, locale:), target: "activity_indicator", method: :morph, html:)
        end
        Attention.broadcast if refresh
        work_changed(wait: WORK_INTERVAL) if activity.work.any?
      end

      def indicator_stream(admin:, locale: I18n.locale) = [ "activity_indicator", admin ? "admin" : "member", locale ]
    end
  end
end
