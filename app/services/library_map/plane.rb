class LibraryMap
  # Places of the neighbourhoods, from 0 to 1 both ways: the closer in meaning, the closer on the plane, as well as two
  # dimensions allow (multidimensional scaling, by stress majorization).
  class Plane
    ROUNDS = 200
    ATTEMPTS = 8

    # known: places to start from, those of the first centres.
    def initialize(centres, known)
      cosines = Embeddings.cosines(centres, centres)
      farthest = 1 - cosines.flatten.min
      @distances = cosines.map { |row| row.map { |cosine| farthest.zero? ? 0.0 : (1 - cosine) / farthest } }
      @known = known
    end

    def places
      starts = @known.any? ? [ complete(@known) ] : Array.new(ATTEMPTS) { |attempt| scattered(attempt) }
      fit(starts.map { settle(it) }.min_by { stress(it) })
    end

    private

    def scattered(attempt)
      random = Random.new(SEED + attempt)
      Array.new(@distances.size) { [ random.rand, random.rand ] }
    end

    # A new neighbourhood starts next to the one it is closest to.
    def complete(places)
      random = Random.new(SEED)
      places + (places.size...@distances.size).map do |index|
        x, y = places[@distances[index].first(places.size).each_with_index.min.last]
        [ x + ((random.rand - 0.5) / 10), y + ((random.rand - 0.5) / 10) ]
      end
    end

    def settle(places)
      ROUNDS.times do
        places = places.each_with_index.map do |(x, y), one|
          pulls = places.each_with_index.filter_map do |(other_x, other_y), other|
            next if one == other

            ratio = @distances[one][other] / [ Math.hypot(x - other_x, y - other_y), 1e-6 ].max
            [ other_x + (ratio * (x - other_x)), other_y + (ratio * (y - other_y)) ]
          end
          pulls.transpose.map { it.sum / pulls.size }
        end
      end
      places
    end

    def stress(places)
      places.each_with_index.to_a.combination(2).sum { |(a, one), (b, other)| (Math.hypot(a[0] - b[0], a[1] - b[1]) - @distances[one][other])**2 }
    end

    def fit(places)
      places.transpose.map do |values|
        low, high = values.minmax
        values.map { high == low ? 0.5 : (it - low) / (high - low) }
      end.transpose
    end
  end
end
