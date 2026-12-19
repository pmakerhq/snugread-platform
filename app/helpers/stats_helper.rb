module StatsHelper
  # "45 min", "2 h 05 min"
  def stats_duration(seconds)
    minutes = (seconds / 60.0).round
    return t("stats.duration.minutes", count: minutes) if minutes < 60

    t("stats.duration.hours_minutes", hours: number_with_delimiter(minutes / 60), minutes: format("%02d", minutes % 60))
  end
end
