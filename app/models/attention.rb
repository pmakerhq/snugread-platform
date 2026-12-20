# What waits for an admin: suggestions to review, duplicates to resolve, unreadable files, failed
# background jobs. Counted for the header badge, the account menu and the Activity page; cached briefly
# because the header renders on every page, and refreshed live through the admin activity stream.
module Attention
  KEY = "attention/counts"
  TTL = 30.seconds
  KINDS = %i[ reviews duplicates problem_files failed_jobs ].freeze

  Counts = Data.define(*KINDS) do
    def total = to_h.values.sum
  end

  class << self
    def counts
      Rails.cache.fetch(KEY, expires_in: TTL) do
        Counts.new(reviews: Book.awaiting_review.count, duplicates: DuplicateGroup.resolution_open.count,
                   problem_files: Book.problem_files.count, failed_jobs: BackgroundJob.failed_count)
      end
    end

    # Forgets the counts and lets open pages know, batched with the book updates.
    def changed
      Rails.cache.delete(KEY)
      Books::LiveUpdates.notify
    end

    def broadcast
      Rails.cache.delete(KEY)
      html = ApplicationController.render(partial: "shared/attention_badge", locals: { counts: counts })
      Turbo::StreamsChannel.broadcast_update_to([ "activity", "admin" ], targets: "[data-attention-badge]", html:)
    end
  end
end
