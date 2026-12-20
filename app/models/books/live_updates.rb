module Books
  # Tells every open page that book state changed. Changes are batched: the first one schedules a
  # single job a second later, the ones in between ride along, so a 1,000-file import sends about one
  # refresh per second instead of one per book.
  module LiveUpdates
    STREAM = "books"
    WINDOW = 1.second
    KEY = "books/live_updates/scheduled"
    LISTED = 5

    Activity = Data.define(:total, :done, :failed, :running, :failures) do
      def active? = total.positive?
    end

    class << self
      def notify
        return unless Rails.cache.write(KEY, true, unless_exist: true, expires_in: 10.seconds)

        LiveUpdatesJob.set(wait: WINDOW).perform_later
      end

      # Books still waiting or being worked on, and how many of that batch are already done. The
      # metadata lookup is left to the book pills: rate limits can stretch it over hours.
      def activity
        busy = Book.where(removed_at: nil).where("books.status = 'pending' OR (books.activity IS NOT NULL AND books.activity != 'enriching')")
        total_busy = busy.count
        return Activity.new(total: 0, done: 0, failed: 0, running: [], failures: []) if total_busy.zero?

        since = busy.minimum(:updated_at)
        settled = Book.where(removed_at: nil, status: %w[ ready failed ], analyzed_at: since..)
        failures = settled.failed
        Activity.new(total: total_busy + settled.count, done: settled.count, failed: failures.count,
                     running: busy.order(Arel.sql("books.activity IS NULL"), :updated_at).limit(LISTED).to_a,
                     failures: failures.order(analyzed_at: :desc).limit(LISTED).to_a)
      end

      def broadcast
        Rails.cache.delete(KEY)
        Turbo::StreamsChannel.broadcast_refresh_to(STREAM)
        activity = self.activity
        [ true, false ].each do |admin|
          html = ApplicationController.render(Sr::ActivityIndicatorComponent.new(activity:, admin:), layout: false)
          Turbo::StreamsChannel.broadcast_replace_to([ "activity", admin ? "admin" : "member" ], target: "activity_indicator", method: :morph, html:)
        end
        Attention.broadcast
      end
    end
  end
end
