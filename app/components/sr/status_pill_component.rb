module Sr
  # Icon and word in a tinted pill. Only the states the app shows today.
  class StatusPillComponent < ApplicationComponent
    STATUSES = {
      analyzing: [ "info", "arrow-path" ],
      finished: [ "success", "check-circle" ],
      failed: [ "danger", "exclamation-circle" ],
      not_started: [ nil, "bookmark" ]
    }.freeze

    def initialize(status:, label: nil)
      raise ArgumentError, "unknown status #{status}" unless STATUSES.key?(status.to_sym)

      @status = status.to_sym
      @label = label
    end

    def call
      tone, icon = STATUSES.fetch(@status)
      tag.span(class: class_names("sr-pill", ("sr-pill--#{tone}" if tone))) do
        safe_join([ sr_icon(icon, small: true), @label || t("sr.status_pill.#{@status}") ])
      end
    end
  end
end
