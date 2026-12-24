module Reader
  # The sleep timer of every reader: its panel (`sleep_panel`), the dimming over the page and the card shown when time
  # is up. chapters: whether the reader knows where a chapter ends.
  class SleepComponent < ApplicationComponent
    MINUTES = [ 15, 30, 45 ].freeze

    def initialize(chapters: false)
      @chapters = chapters
    end

    def chapters? = @chapters

    def actions
      %w[
        reader:relocate@document->reader-sleep#relocated reader:toc@document->reader-sleep#contents reader-pace:left@document->reader-sleep#left
        reader-listen:sentence@document->reader-sleep#sentence reader-listen:state@document->reader-sleep#listening
        visibilitychange@document->reader-sleep#tick pageshow@window->reader-sleep#tick
      ].join(" ")
    end

    def labels
      { read: t("reader.sleep.keep_reading"), listen: t("reader.sleep.keep_listening"), stop: t("reader.sleep.stop"), chapter: t("reader.sleep.chapter"),
        untilChapter: t("reader.sleep.until_chapter"), untilTime: t("reader.sleep.until_time", time: "{time}") }
    end
  end
end
