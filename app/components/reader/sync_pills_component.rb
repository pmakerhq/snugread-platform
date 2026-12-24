module Reader
  # What became of the reading position when it is not on the server: waiting on this device, or refused.
  # Shown by the reading-progress Stimulus controller. Compact: a phone only shows the icon, in a bar full of buttons.
  class SyncPillsComponent < ApplicationComponent
    def initialize(compact: false)
      @compact = compact
    end

    def call
      safe_join([
        pill("offline", :offline, "signal-slash"),
        pill("error", :not_saved, "exclamation-triangle", "sr-pill--warning")
      ])
    end

    private
      def pill(target, key, icon, tone = nil)
        # i18n-tasks-use t("reading_progress.offline")
        # i18n-tasks-use t("reading_progress.not_saved")
        text = t("reading_progress.#{key}")
        # The bar of a comic read from right to left is reversed, not its words.
        tag.span(safe_join([ sr_icon(icon, small: true), tag.span(text, class: { "max-sm:sr-only": @compact }) ]), class: class_names("sr-pill", tone), role: "status", dir: "ltr",
                 title: (text if @compact), hidden: true, data: { reading_progress_target: target })
      end
  end
end
