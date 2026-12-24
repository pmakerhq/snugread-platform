module Sr
  # A neighbourhood of the library map as a shelf of its most typical books, with its name and its counts.
  # See docs/design-system/components/LibraryMap.md.
  class MapAreaComponent < ApplicationComponent
    SIZES = "64px".freeze

    # placed: put where the area is on the map, in a .sr-map; false in a row of others.
    def initialize(place:, placed: false)
      @place = place
      @placed = placed
    end

    private
      attr_reader :place

      def position = ("grid-area: #{place.row + 1} / #{place.column + 1}" if @placed)
      def counts = helpers.map_counts(place)
  end
end
