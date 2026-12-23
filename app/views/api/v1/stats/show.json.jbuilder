json.(@stats, :period, :books_finished, :seconds, :pages, :streak, :granularity)
json.buckets @stats.buckets, :date, :seconds
