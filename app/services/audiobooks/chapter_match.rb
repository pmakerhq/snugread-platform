module Audiobooks
  # Where each chapter of an audiobook starts in its book: the first and coarsest answer to "where are we". Chapters pair
  # up in order, by their title, else ("Track 07") by how far into the audio and into the text they are. Whatever finds no
  # pair is left out: between two pairs the place is worked out from the time.
  class ChapterMatch
    # Chapters without a telling title pair up when they are this close, as a share of the whole.
    NEAR = 0.03
    # A number used in several parts of the book pairs up when it is this close.
    FAR = 0.25
    WORDS = /\A(?:chapters?|chapitres?|ch|chap|kapitel|capitulo|capitolo|hoofdstuk|part|partie|teil|book|livre|section)\z/
    NUMBERS = [ %w[ one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty ],
                %w[ un deux trois quatre cinq six sept huit neuf dix onze douze treize quatorze quinze seize dix-sept dix-huit dix-neuf vingt ] ]
              .flat_map { |list| list.each_with_index.map { |word, index| [ word, index + 1 ] } }.to_h.merge("premier" => 1, "premiere" => 1, "first" => 1).freeze
    # They count files, not chapters: "Track 02" is often the first chapter, after the credits.
    FILES = /\A(?:track|piste|cd|disc|disk|disque|0\d*)\z/
    ROMAN = /\Am{0,3}(?:cm|cd|d?c{0,3})(?:xc|xl|l?x{0,3})(?:ix|iv|v?i{0,3})\z/
    ROMAN_VALUES = { "i" => 1, "v" => 5, "x" => 10, "l" => 50, "c" => 100, "d" => 500, "m" => 1000 }.freeze

    Entry = Data.define(:number, :words, :share, :place)

    # [ [ time, share of the book ], ... ], both growing. From the start of the book to its end without chapters.
    def self.call(audiobook) = new(audiobook).call

    def initialize(audiobook)
      @audiobook = audiobook
      @rows = audiobook.book.sections.to_a
    end

    def call
      return [] if @rows.empty?

      pairs = pair(audio_entries, book_entries)
      points = pairs.map { |audio, text| [ @audiobook.chapters[audio]["start"], book_entries[text].place ] }
      # A first chapter that starts with the audio leaves the title page and the preface before it unread.
      points.unshift([ 0.0, first_place(points) ]) unless points.first&.first&.zero?
      points << [ @audiobook.duration, last_place(pairs) ]
      points.each_with_object([]) { |point, kept| kept << point if kept.empty? || (point[0] > kept.last[0] && point[1] > kept.last[1]) }
            .map { |time, place| [ time.round(3), place.round(6) ] }
    end

    private

    # Without a sign that the audio reads what comes before chapter 1 (title page, contents), it starts there.
    def first_place(points)
      opening = book_entries.find { _1.number == 1 }&.place
      opening && points.none? { |_, place| place <= opening } ? opening : 0.0
    end

    # The last chapter of the audio ends where the next one of the book starts: notes and licenses are not read aloud.
    def last_place(pairs)
      audio, text = pairs.last
      (book_entries[text + 1]&.place if text && audio == @audiobook.chapters.size - 1) || 1.0
    end

    def audio_entries
      @audiobook.chapters.map { |chapter| entry(chapter["title"], chapter["start"] / @audiobook.duration, nil) }
    end

    def book_entries
      @book_entries ||= begin
        total = @rows.sum(&:characters).to_f
        contents.map do |row, share, title|
          entry(title, total.zero? ? 0 : (@rows.take_while { _1 != row }.sum(&:characters) + (share * row.characters)) / total,
                row.start_fraction + (share * (row.end_fraction - row.start_fraction)))
        end.sort_by(&:place)
      end
    end

    # [ section, share of it, title ]
    def contents
      by_href = @rows.index_by(&:href)
      places = @audiobook.book.format_epub? ? Books::TextExtractor.epub_places(@audiobook.book) : []
      places = places.filter_map { |href, share, title| [ by_href[href], share, title ] if by_href[href] }
      places.presence || @rows.select(&:title).map { [ _1, 0.0, _1.title ] }
    end

    def entry(title, share, place)
      tokens = title.to_s.downcase.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").scan(/[[:alnum:]]+(?:-[[:alnum:]]+)*/)
      number, rest = numbered(tokens)
      Entry.new(number:, words: rest.reject { _1.match?(WORDS) || _1.match?(/\A\d+\z/) }, share:, place:)
    end

    # "Chapter XII: The Storm" is 12 and "the storm". Without the word chapter, a lone "I" at the start is a pronoun.
    def numbered(tokens)
      tokens = tokens.drop(tokens[1].to_s.match?(/\A\d+\z/) ? 2 : 1) while tokens.first.to_s.match?(FILES)
      word = tokens.each_index.select { |index| tokens[index].match?(WORDS) && number(tokens[index + 1]) }.last
      at = word ? word + 1 : 0
      value = number(tokens[at]) if word || tokens.size == 1 || tokens.first.to_s.match?(/\A\d|../)
      value ? [ value, tokens.first(at) + tokens.drop(at + 1) ] : [ nil, tokens ]
    end

    def number(token)
      return if token.nil?
      return token.to_i if token.match?(/\A\d{1,4}\z/)
      return NUMBERS[token] if NUMBERS.key?(token)
      return unless token.match?(ROMAN)

      value = token.chars.map { ROMAN_VALUES[_1] }.each_cons(2).sum { |a, b| a < b ? -a : a } + ROMAN_VALUES[token[-1]]
      value if value < 100 # "mix", "di"
    end

    # 0 to 2. Two different numbers never match, unless the words say it is the same chapter.
    def score(audio, text)
      apart = (audio.share - text.share).abs
      near = [ 1 - (apart / NEAR), -1.0 ].max
      common = audio.words.empty? || text.words.empty? ? 0 : 2.0 * (audio.words & text.words).size / (audio.words.uniq.size + text.words.uniq.size)
      return common + (near / 10) if common >= 0.6
      return 0 if audio.words.any? && text.words.any?

      # Numbers that start again in each part of a book count only at about the right place.
      same = numbers[audio.number] if audio.number
      return same == 1 || apart < FAR ? 0.8 + (near / 10) : 0 if same && audio.number == text.number

      # That the first track starts where the book starts says nothing: see first_place.
      same || audio.share.zero? ? 0 : [ near / 2, 0 ].max
    end

    # How many chapters of the book have each number.
    def numbers = @numbers ||= book_entries.filter_map(&:number).tally

    # The best pairs in order, [ [ audio, text ], ... ].
    def pair(audio, text)
      best = Array.new(audio.size + 1) { Array.new(text.size + 1, 0.0) }
      audio.each_index do |a|
        text.each_index do |t|
          best[a + 1][t + 1] = [ best[a][t + 1], best[a + 1][t], best[a][t] + score(audio[a], text[t]) ].max
        end
      end
      pairs = []
      a = audio.size
      t = text.size
      while a.positive? && t.positive?
        if best[a][t] == best[a - 1][t] then a -= 1
        elsif best[a][t] == best[a][t - 1] then t -= 1
        else pairs.unshift([ a -= 1, t -= 1 ])
        end
      end
      pairs
    end
  end
end
