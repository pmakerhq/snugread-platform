module Audiobooks
  # Finds the sentences of a book in what a transcription heard, and when each starts. Whisper-like servers mishear names
  # and numbers, so only runs of RUN words found once on each side count; the words between two of them are placed in
  # proportion. The whole book is searched: neither the chapters nor the place reached so far have to be right.
  class SentenceMatch
    RUN = 3
    # A sentence is timed when a known run is at most this many words away on both sides, or inside it.
    REACH = 12
    # Fewer runs than this share of the words heard: not this text (other language, abridged, music).
    ENOUGH = 0.15

    # One sentence of the book: words, and its place as shares of the book.
    Sentence = Data.define(:words, :start, :end)

    # Every sentence of a book, from the text kept by the search index.
    def self.sentences(book)
      body = BookSearchEntry.where(rowid: book.id).pick(:body).to_s
      book.sections.flat_map do |row|
        pieces = Books::Sentences.split(body[row.text_offset, row.characters].to_s)
        lengths = pieces.map { Extractors.letters(_1).length }
        total = lengths.sum
        next [] if total.zero? || row.start_fraction == row.end_fraction

        before = 0
        pieces.zip(lengths).map do |piece, length|
          from, before = before, before + length
          place = ->(letters) { row.start_fraction + (letters.fdiv(total) * (row.end_fraction - row.start_fraction)) }
          Sentence.new(words: words(piece), start: place.(from), end: place.(before))
        end
      end
    end

    def self.words(text) = text.downcase.tr("’", "'").scan(/[[:alnum:]]+/)

    def initialize(sentences)
      @sentences = sentences
      @words = sentences.flat_map(&:words)
      @runs = unique_runs(@words)
    end

    # segments: [ { "start", "end", "text" } ] in seconds. Gives [ [ time, start, end ], ... ], empty when it is another text.
    def call(segments)
      heard = segments.flat_map { |segment| timed(segment) }
      known = growing(unique_runs(heard.map(&:first)).filter_map { |run, at| [ @runs[run], at ] if @runs[run] }.sort_by(&:last))
      return [] if known.size < [ heard.size * ENOUGH, 1 ].max

      at = 0
      found = @sentences.filter_map do |sentence|
        first = at
        at += sentence.words.size
        time = time_of(first, at, known, heard) unless sentence.words.empty?
        [ time.round(2), sentence.start.round(9), sentence.end.round(9) ] if time
      end
      found.each_with_object([]) { |sentence, kept| kept << sentence if kept.empty? || sentence[0] > kept.last[0] }
    end

    private

    # Each word with its time: words last in proportion to their letters.
    def timed(segment)
      words = self.class.words(segment["text"].to_s)
      start, finish = segment.values_at("start", "end").map(&:to_f)
      per_letter = (finish - start) / [ words.sum(&:length), 1 ].max
      before = 0
      words.map do |word|
        time = start + (before * per_letter)
        before += word.length
        [ word, time ]
      end
    end

    # Runs of words that appear once => where.
    def unique_runs(words)
      seen = Hash.new(0)
      where = {}
      words.each_cons(RUN).with_index { |run, at| where[run] = at if (seen[run] += 1) == 1 }
      where.select { |run, _| seen[run] == 1 }
    end

    # The longest list of pairs [ place in the book, place in the audio ] where both grow.
    def growing(pairs)
      tails = []
      previous = {}
      pairs.each do |pair|
        at = tails.bsearch_index { _1[0] >= pair[0] } || tails.size
        previous[pair] = tails[at - 1] if at.positive?
        tails[at] = pair
      end
      kept = []
      pair = tails.last
      while pair
        kept.unshift(pair)
        pair = previous[pair]
      end
      # A few runs found far away by chance.
      middle = kept[kept.size / 2]&.first
      kept.select { |place, _| (place - middle).abs <= pairs.size * 3 + 100 }
    end

    def time_of(first, last, known, heard)
      after = known.bsearch_index { _1[0] >= first } || known.size
      following = known[after]
      return heard[following[1]][1] if following && following[0] == first

      before = known[after - 1] if after.positive?
      return unless following && following[0] - first <= [ REACH, last - first ].max && (before.nil? || first - before[0] <= REACH + RUN || following[0] < last)

      if before && following[0] - before[0] <= 4 * REACH
        share = (first - before[0]).fdiv(following[0] - before[0])
        heard[(before[1] + (share * (following[1] - before[1]))).round][1]
      else
        heard[[ following[1] - (following[0] - first), 0 ].max][1]
      end
    end
  end
end
