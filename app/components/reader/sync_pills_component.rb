module Reader
  # What became of the reading position when it is not on the server: waiting on this device, or refused.
  # Shown by the reading-progress Stimulus controller.
  class SyncPillsComponent < ApplicationComponent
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
        tag.span(safe_join([ sr_icon(icon, small: true), t("reading_progress.#{key}") ]), class: class_names("sr-pill", tone), role: "status",
                 hidden: true, data: { reading_progress_target: target })
      end
  end
end
