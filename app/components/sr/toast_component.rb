module Sr
  class ToastComponent < ApplicationComponent
    ICONS = { success: "check-circle", info: "information-circle", warning: "exclamation-triangle", danger: "exclamation-circle" }.freeze

    # One link or ghost button. What it does must also be reachable elsewhere: the toast may be gone.
    renders_one :action

    # Danger toasts stay until dismissed (the toast notification contract); others auto-dismiss after 6 seconds.
    def initialize(title:, tone: :info, body: nil, dismissible: true, timeout: 6000)
      @title = title
      @tone = tone.to_sym
      @body = body
      @dismissible = dismissible
      @timeout = timeout
    end

    def danger?
      @tone == :danger
    end

    def data
      { controller: "notification", notification_delay_value: (@timeout unless danger? || @timeout.nil?) }.compact
    end
  end
end
