module Stats
  # Time read per bucket as a server-rendered SVG. Each bar has a <title>; a visually hidden table
  # carries the same numbers as the accessible alternative.
  class BarChartComponent < ApplicationComponent
    STEP = 12
    HEIGHT = 100

    # buckets: ReadingStats::Bucket list, oldest first; granularity: :day, :month or :year.
    def initialize(buckets:, granularity:, label:)
      @buckets = buckets
      @granularity = granularity
      @label = label
    end

    def render? = @buckets.any?

    def bar_attributes(bucket, index)
      height = bucket.seconds.zero? ? 0 : [ bucket.seconds.to_f / peak * HEIGHT, 2 ].max
      { x: index * STEP + 1, y: HEIGHT - height, width: STEP - 2, height: height,
        class: class_names("sr-chart__bar", "sr-chart__bar--current": index == @buckets.size - 1) }
    end

    def view_box = "0 0 #{@buckets.size * STEP} #{HEIGHT}"

    def date_label(date)
      case @granularity
      when :day then l(date, format: t("stats.chart.day_format"))
      when :month then l(date, format: t("stats.chart.month_format"))
      else l(date, format: t("stats.chart.year_format"))
      end
    end

    def duration(bucket) = helpers.stats_duration(bucket.seconds)

    def peak = @peak ||= [ @buckets.map(&:seconds).max, 1 ].max
  end
end
