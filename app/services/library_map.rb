# Draws the map: the books in neighbourhoods by what they are about (BookMeaning), and the neighbourhoods on a plane.
# New books join the closest neighbourhood and nothing else moves. The map is drawn again once the library has changed
# a lot, starting from the one there was: a place readers know stays about where it is.
class LibraryMap
  # Fewer books are seen at a glance on the library page.
  MINIMUM = 24
  AREAS = (4..16)
  # Drawn again when this share of the books came or left since.
  CHANGED = 0.25
  ROUNDS = 12
  SEED = 167 # the same library gives the same map

  class << self
    def available? = Setting.search_by_meaning? && MapArea.exists?

    # Called once the vectors are up to date.
    def refresh
      total = vectors.count
      placed = vectors.where.not(book_meanings: { map_area_id: nil }).count
      drawn = MapArea.sum(:drawn_books)
      if total < MINIMUM then MapArea.destroy_all
      elsif placed < drawn * (1 - CHANGED) || total > drawn * (1 + CHANGED) then draw(keep: placed.positive?)
      elsif placed < total then place
      end
    end

    # keep: start from the areas there are; not after a change of model, which makes their centres meaningless.
    def draw(keep: false)
      rows = vectors.order(:id).pluck("book_meanings.id", :vector)
      areas = keep ? MapArea.order(:id).to_a : []
      size = Math.sqrt(rows.size / 2.0).round.clamp(AREAS)
      centres, owners = group(rows.map(&:last), areas.map(&:centre).first(size), size)
      scores = Embeddings.cosines(rows.map(&:last), centres)
      places = Plane.new(centres, areas.first(centres.size).map { [ it.x, it.y ] }).places

      MapArea.transaction do
        MapArea.where.not(id: areas.first(centres.size)).destroy_all
        drawn = centres.each_with_index.map do |centre, index|
          area = areas[index] || MapArea.new
          area.update!(centre:, x: places[index].first, y: places[index].last, drawn_books: owners.count(index))
          area
        end
        rows.each_with_index { |(id, _), row| BookMeaning.where(id:).update_all(map_area_id: drawn[owners[row]].id, map_distance: 1 - scores[row][owners[row]]) }
        MapArea.where(drawn_books: 0).destroy_all
        MapArea.name_all
      end
    end

    def place
      areas = MapArea.order(:id).to_a
      rows = vectors.where(book_meanings: { map_area_id: nil }).pluck("book_meanings.id", :vector)
      Embeddings.cosines(rows.map(&:last), areas.map(&:centre)).zip(rows) do |scores, (id, _)|
        score, index = scores.each_with_index.max
        BookMeaning.where(id:).update_all(map_area_id: areas[index].id, map_distance: 1 - score)
      end
    end

    private

    # What a book is about says where it goes. Its opening does not: two novels can begin with the same weather.
    def vectors = MeaningVector.about.joins(book_meaning: :book).merge(BookMeaning.current).merge(Book.browsable)

    # k-means: [ centres, index of the centre of each vector ].
    def group(vectors, centres, size)
      centres = seeds(vectors, centres, size)
      numbers = vectors.map { it.unpack("c*") }
      owners = nil
      ROUNDS.times do
        latest = Embeddings.cosines(vectors, centres).map { |scores| scores.each_with_index.max.last }
        break if latest == owners

        owners = latest
        members = numbers.group_by.with_index { |_, index| owners[index] }
        centres = centres.each_with_index.map { |centre, index| members[index] ? Embeddings.pack(members[index].transpose.map(&:sum)) : centre }
      end
      [ centres, owners ]
    end

    # Completes the centres there are with books far from all of them (k-means++).
    def seeds(vectors, centres, size)
      random = Random.new(SEED)
      centres = [ vectors[random.rand(vectors.size)] ] if centres.empty?
      closest = Embeddings.cosines(vectors, centres).map(&:max)
      while centres.size < size
        weights = closest.map { |score| (1 - score)**2 }
        target = random.rand * weights.sum
        centres += [ vectors[weights.index { (target -= it) <= 0 } || 0] ]
        closest = closest.zip(Embeddings.cosines(vectors, [ centres.last ])).map { |score, (latest)| [ score, latest ].max }
      end
      centres
    end
  end
end
