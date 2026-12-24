module Search
  # Books by what their text means (BookMeaning): the description and the opening of every book, and the passages this
  # reader has read. Every vector is compared: 10,000 books take about 50 ms.
  class Meaning
    # Among hundreds of passages some come close to anything: they must do better than a description.
    HANDICAP = { "about" => 0.0, "opening" => 0.08, "passage" => 0.08 }.freeze
    # An answer this far behind the best one is another book.
    SPREAD = 0.2
    EXCERPT = 280

    Candidate = Data.define(:id, :book_id, :kind, :section, :text_offset, :characters)

    def initialize(query, user:)
      @query = query
      @user = user
    end

    def matches
      rows = scope.pluck(:id, "book_meanings.book_id", :kind, :section, :text_offset, :characters, :vector)
      return [] if rows.empty?

      scores = Embeddings.cosines(rows.map(&:last), [ Embeddings.question(@query) ])
      best = nil
      found = {}
      scores.each_with_index.map { |(score), index| [ score - HANDICAP.fetch(rows[index][2]), index ] }.sort_by { -it.first }.each do |score, index|
        break if found.size == Closest::SIZE || (best && score < best - SPREAD)

        candidate = Candidate.new(*rows[index].first(6))
        next if found.key?(candidate.book_id) || !visible?(candidate)

        best ||= score
        found[candidate.book_id] = candidate
      end
      describe(found)
    end

    private

    # Passages only of the books this reader has opened or finished.
    def scope
      vectors = MeaningVector.joins(book_meaning: :book).merge(BookMeaning.current).merge(Book.browsable)
      own = [ @user.reading_progresses, @user.read_statuses.read ].map { vectors.where(book_meanings: { book_id: it.select(:book_id) }) }
      own.reduce(vectors.where.not(kind: :passage), :or)
    end

    def visible?(candidate)
      return true unless candidate.kind == "passage"

      @read ||= Hash.new { |read, id| read[id] = Books::ReadText.new(book: Book.find(id), user: @user).complete_sections }
      candidate.section < @read[candidate.book_id]
    end

    def describe(found)
      books = Book.with_card_data.includes(:tags).where(id: found.keys).index_by(&:id)
      titles = BookSection.where(book_id: found.keys).where(position: found.values.filter_map(&:section)).pluck(:book_id, :position, :title).to_h { |id, position, title| [ [ id, position ], title ] }
      found.filter_map do |id, candidate|
        book = books[id] or next
        about = candidate.kind == "about"
        text = about ? Extractors.plain_text(book.description).presence || book.tags.map(&:name).join(", ") : stored_text(candidate)
        Closest::Match.new(book:, kind: candidate.kind, text: excerpt(text), section: (titles[[ id, candidate.section ]] unless about))
      end
    end

    def stored_text(candidate) = BookSearchEntry.where(rowid: candidate.book_id).pick(:body).to_s[candidate.text_offset, candidate.characters]

    def excerpt(text) = (Books::Sentences.first(text.squish, EXCERPT) if text.present?)
  end
end
