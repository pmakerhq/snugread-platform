# Draws the map: the books in neighbourhoods by what they are about (BookMeaning), and the neighbourhoods in rows of
# COLUMNS, the close ones next to each other. New books join the closest neighbourhood and nothing else moves. The map is
# drawn again once the library has changed a lot, starting from the one there was: a place readers know stays about
# where it is.
class LibraryMap
  # Fewer books are seen at a glance on the library page.
  MINIMUM = 24
  AREAS = (4..16)
  COLUMNS = 4
  # Drawn again when this share of the books came or left since.
  CHANGED = 0.25
  ROUNDS = 12
  SEED = 167 # the same library gives the same map
  COVERS = 4

  # An area as a user sees it: how many books it has, how many of them they have read, the most typical ones, and the
  # other areas from the closest.
  Place = Data.define(:area, :books_count, :read_count, :books, :close_to) do
    delegate :id, :name, :subjects, :row, :column, to: :area
  end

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

      MapArea.transaction do
        MapArea.where.not(id: areas.first(centres.size)).destroy_all
        drawn = centres.each_with_index.map do |centre, index|
          area = areas[index] || MapArea.new
          area.position ||= index
          area.tap { it.update!(centre:, drawn_books: owners.count(index)) }
        end
        settle(rows.each_with_index.map { |(id, _), row| [ id, drawn[owners[row]].id, 1 - scores[row][owners[row]] ] })
        MapArea.where(drawn_books: 0).destroy_all
        arrange
      end
      MapArea.name_all
    end

    def place
      areas = MapArea.order(:id).to_a
      rows = vectors.where(book_meanings: { map_area_id: nil }).pluck("book_meanings.id", :vector)
      settle(Embeddings.cosines(rows.map(&:last), areas.map(&:centre)).zip(rows).map { |scores, (id, _)| [ id, areas[scores.index(scores.max)].id, 1 - scores.max ] })
    end

    # Every area of the map with books in it, from the top left.
    def places(user)
      counts = BookMeaning.joins(:book).merge(Book.browsable).group(:map_area_id).count
      reads = BookMeaning.joins(book: :read_statuses).merge(Book.browsable).merge(user.read_statuses.read).group(:map_area_id).count
      areas = MapArea.order(:position).select { counts.key?(it.id) }
      scores = Embeddings.cosines(areas.map(&:centre), areas.map(&:centre))
      areas.zip(scores).map do |area, row|
        close_to = areas.zip(row).sort_by { -it.last }.map(&:first) - [ area ]
        Place.new(area:, books_count: counts[area.id], read_count: reads.fetch(area.id, 0), books: area.typical.with_card_data.limit(COVERS).to_a, close_to:)
      end
    end

    private

    # [ [ id of a BookMeaning, id of its area, distance from the centre ] ], in one statement: thousands of them would hold
    # the write lock of SQLite for seconds on a small server.
    def settle(places)
      BookMeaning.connection.exec_update(<<~SQL.squish, "BookMeaning Update", [ places.to_json ])
        UPDATE book_meanings SET map_area_id = value ->> 1, map_distance = value ->> 2 FROM json_each(?) WHERE book_meanings.id = value ->> 0
      SQL
    end

    # Two areas change places as long as that brings the close ones nearer to each other.
    # ponytail: stops at the first arrangement no swap improves, not the best of all; 16 areas do not need more.
    def arrange
      areas = MapArea.order(:position, :id).to_a
      scores = Embeddings.cosines(areas.map(&:centre), areas.map(&:centre))
      least = scores.flatten.min
      pulls = scores.map { |row| row.map { (it - least)**2 } }
      cells = areas.each_index.map { it.divmod(COLUMNS) }
      strain = ->(one, cell) { areas.each_index.sum { |other| other == one ? 0 : pulls[one][other] * Math.hypot(cell[0] - cells[other][0], cell[1] - cells[other][1]) } }
      loop do
        swapped = areas.each_index.to_a.combination(2).count do |one, other|
          before = strain[one, cells[one]] + strain[other, cells[other]]
          cells[one], cells[other] = cells[other], cells[one]
          next true if strain[one, cells[one]] + strain[other, cells[other]] < before - 1e-6

          cells[one], cells[other] = cells[other], cells[one]
          false
        end
        break if swapped.zero?
      end
      areas.zip(cells) { |area, (row, column)| area.update!(position: (row * COLUMNS) + column) }
    end

    # What a book is about says where it goes. Its opening does not: two novels can begin with the same weather.
    def vectors = MeaningVector.about.joins(book_meaning: :book).merge(BookMeaning.current).merge(Book.browsable)

    # k-means: [ centres, index of the centre of each vector ].
    def group(vectors, centres, size)
      centres = seeds(vectors, centres, size)
      numbers = vectors.map { it.unpack("c*") }
      owners = nil
      ROUNDS.times do
        latest = Embeddings.cosines(vectors, centres).map { |scores| scores.index(scores.max) }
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
