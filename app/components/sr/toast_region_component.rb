module Sr
  # The single toast container of the layout; turns flash messages into toasts.
  class ToastRegionComponent < ApplicationComponent
    TONES = { "notice" => :success, "alert" => :danger }.freeze

    def initialize(flash:)
      @flash = flash
    end

    def call
      tag.div(id: "toasts", class: "sr-toasts", aria: { live: "polite" }) do
        safe_join(@flash.to_hash.slice(*TONES.keys).map { |type, message| render ToastComponent.new(title: message, tone: TONES.fetch(type)) })
      end
    end
  end
end
