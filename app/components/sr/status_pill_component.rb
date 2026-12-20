module Sr
  # Icon and word in a tinted pill. A busy state spins its icon, unless the user prefers reduced motion.
  class StatusPillComponent < ApplicationComponent
    STATUSES = {
      analyzing: [ "info", "arrow-path" ],
      finished: [ "success", "check-circle" ],
      failed: [ "danger", "exclamation-circle" ],
      not_started: [ nil, "bookmark" ],
      # Per book, from Book#live_state.
      queued: [ nil, "clock" ],
      extracting_cover: [ "info", "photo" ],
      enriching: [ "info", "cloud-arrow-down" ],
      organizing: [ "info", "folder-open" ],
      repairing: [ "info", "arrow-path" ],
      ready: [ "success", "check-circle" ],
      # Books::Verification and Book#needs_review?.
      verified: [ "success", "check-badge" ],
      needs_review: [ "warning", "eye" ]
    }.freeze

    BUSY = %i[ analyzing extracting_cover enriching organizing repairing ].freeze

    def initialize(status:, label: nil)
      raise ArgumentError, "unknown status #{status}" unless STATUSES.key?(status.to_sym)

      @status = status.to_sym
      @label = label
    end

    def call
      tone, icon = STATUSES.fetch(@status)
      tag.span(class: class_names("sr-pill", ("sr-pill--#{tone}" if tone))) do
        safe_join([ sr_icon(icon, small: true, class: class_names("sr-icon", "sr-icon--sm", "motion-safe:animate-spin": BUSY.include?(@status))), @label || t("sr.status_pill.#{@status}") ])
      end
    end
  end
end
