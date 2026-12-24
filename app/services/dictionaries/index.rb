module Dictionaries
  # The words of a dictionary in a small SQLite file of its own, in storage/cache/dictionaries: a lookup reads a few
  # pages of it, whatever the size of the dictionary. Disposable: built again from the dictionary when it is gone.
  class Index
    # Raise it when the content of the index changes.
    VERSION = 1
    MAX_WORDS = 5_000_000
    MAX_ENTRIES = 8
    HEADWORD, SYNONYM, STEM = 0, 1, 2

    SCHEMA = <<~SQL.freeze
      CREATE TABLE entries (id INTEGER PRIMARY KEY, word TEXT NOT NULL, offset INTEGER NOT NULL, size INTEGER NOT NULL);
      CREATE TABLE terms (term TEXT NOT NULL, kind INTEGER NOT NULL, word TEXT, entry_id INTEGER NOT NULL);
    SQL

    class << self
      def root = Rails.root.join("storage/cache/dictionaries")

      # The file appears once complete.
      def build(path, stardict, language:)
        root.mkpath
        draft = Pathname("#{path}.#{SecureRandom.hex(4)}.tmp")
        stardict.articles
        database = SQLite3::Database.new(draft.to_s)
        database.execute_batch("PRAGMA journal_mode = OFF; PRAGMA synchronous = OFF; #{SCHEMA}")
        database.transaction { fill(database, stardict, stemmer(language)) }
        database.execute("CREATE INDEX index_terms ON terms (term, kind)")
        database.close
        draft.rename(path)
      ensure
        database&.close unless database&.closed?
        draft&.delete if draft&.exist?
      end

      def open(path, language:)
        database = SQLite3::Database.new(path.to_s, readonly: true)
        yield new(database, stemmer(language))
      ensure
        database&.close
      end

      private

      def fill(database, stardict, stemmer)
        entry = database.prepare("INSERT INTO entries VALUES (?, ?, ?, ?)")
        term = database.prepare("INSERT INTO terms VALUES (?, ?, ?, ?)")
        count = 0
        stardict.each_word do |word, offset, size|
          raise Unreadable, :too_large if count >= MAX_WORDS

          entry.execute(count, word, offset, size)
          term.execute(Dictionaries.fold(word), HEADWORD, word, count)
          term.execute(Dictionaries.fold(stemmer.stem(word.downcase)), STEM, nil, count) if stemmer && word.exclude?(" ")
          count += 1
        end
        raise Unreadable, :damaged if count.zero?

        synonyms = 0
        stardict.each_synonym do |word, position|
          raise Unreadable, :too_large if (synonyms += 1) > MAX_WORDS

          term.execute(Dictionaries.fold(word), SYNONYM, word, position) if position < count
        end
      ensure
        entry&.close
        term&.close
      end

      # Snowball's, for the languages it knows.
      def stemmer(language)
        name = language && I18nData.languages("EN")[language.upcase].to_s[/\A[[:alpha:]]+/].to_s.downcase
        Mittens::Stemmer.new(language: name) if Mittens::Stemmer.languages.include?(name)
      end
    end

    def initialize(database, stemmer)
      @database = database
      @stemmer = stemmer
    end

    # [ [ headword, offset, size ] ] for a word or one of its listed forms. "Polish" and "polish", or "côte" and "côté",
    # only answer for each other when the word as it is written has no entry.
    def exact(word)
      rows = rows(<<~SQL, [ Dictionaries.fold(word) ])
        SELECT DISTINCT entries.word, entries.offset, entries.size, terms.word FROM terms JOIN entries ON entries.id = terms.entry_id
        WHERE terms.term = ? AND terms.kind < #{STEM} ORDER BY terms.kind, entries.id LIMIT 100
      SQL
      same = [ :itself, :downcase ].lazy.map { |form| rows.select { _1.last.public_send(form) == word.public_send(form) } }.find(&:any?) || rows
      same.map { _1.first(3) }.uniq.first(MAX_ENTRIES)
    end

    # The entries of the closest word with the same stem: "studies" finds "study".
    def inflected(word)
      return [] unless @stemmer

      rows = rows(<<~SQL, [ Dictionaries.fold(@stemmer.stem(word.downcase)), STEM ])
        SELECT entries.word, entries.offset, entries.size FROM terms JOIN entries ON entries.id = terms.entry_id
        WHERE terms.term = ? AND terms.kind = ? ORDER BY entries.id LIMIT 100
      SQL
      closest = rows.map(&:first).min_by { |headword| [ -shared_start(headword.downcase, word.downcase), headword.length ] }
      rows.select { _1.first == closest }.first(MAX_ENTRIES)
    end

    private

    def rows(sql, values) = @database.execute(sql, values)

    def shared_start(one, other) = one.each_char.zip(other.each_char).take_while { |a, b| a == b }.size
  end
end
