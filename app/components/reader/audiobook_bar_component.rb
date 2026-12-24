module Reader
  # The player of an audiobook, or of the narration inside an EPUB: same place and same size as Reader::ListenBarComponent,
  # which leaves for it. Hidden until the reader listens.
  class AudiobookBarComponent < ApplicationComponent
    def self.labels
      { play: I18n.t("reader.audiobook.play"), pause: I18n.t("reader.audiobook.pause"), failed: I18n.t("reader.audiobook.failed"),
        silent: I18n.t("reader.audiobook.silent"), chapter: I18n.t("reader.audiobook.chapter", number: "{number}"),
        left: I18n.t("reader.pace", deep_interpolation: true, time: "{time}", hours: "{hours}", minutes: "{minutes}") }
    end

    # The number is part of the button: an arrow alone does not say how far.
    def skip(icon, seconds, label, keys, action)
      parts = [ sr_icon(icon, small: true), tag.span(seconds, class: "text-label font-semibold tabular-nums", "aria-hidden": true) ]
      tag.button(safe_join(action == "back" ? parts : parts.reverse), type: :button, class: "sr-icon-btn w-auto min-w-11 gap-0.5 px-2",
                 aria: { label:, keyshortcuts: keys }, data: { action: "reader-audiobook##{action}" })
    end
  end
end
