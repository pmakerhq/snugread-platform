module MapsHelper
  # "43 books · 10 read": nothing about those not read.
  def map_counts(place)
    [ t("browse.book_count", count: place.books_count), (t("maps.read", count: place.read_count) if place.read_count.positive?) ].compact.join(" · ")
  end
end
