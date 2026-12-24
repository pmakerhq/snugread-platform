module Reader
  # Time left on the sleep timer, next to the reading position. The reader-sleep controller fills it, wherever it is.
  class SleepChipComponent < ApplicationComponent
    def call
      tag.span(class: "flex flex-none items-center gap-1 tabular-nums text-ink-muted text-body-sm [&[hidden]]:hidden", hidden: true, data: { sleep_chip: true }) do
        safe_join([ sr_icon("moon", small: true), tag.span(t("reader.sleep.title"), class: "sr-sr-only"), tag.span(data: { sleep_left: true }) ])
      end
    end
  end
end
