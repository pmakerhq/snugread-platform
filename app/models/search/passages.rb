module Search
  # Where the words of an exact search are in the text of a book, as Readium locators: the text around them is what to show
  # and the anchor that opens the book there (docs/decisions/0004-text-anchor.md).
  #
  # Same rule as the search in the open book: only what this user has read (Books::ReadText), unless they ask for the whole book.
  #
  # The text goes piece by piece through a small index in memory that cuts words as the search index does, and no further than
  # needed. highlight() and snippet() on the whole text of a book take a time that grows with the square of the matches:
  # seconds for a common word in a long book.
  class Passages
    SIZE = 3
    CONTEXT = 200
    PIECE = 20_000
    # A phrase can go on in the next piece.
    OVERLAP = 1_000
    # Unicode noncharacters: the text of a PDF can hold the control characters that mark the snippets.
    MARK_START = "\u{FDD0}".freeze
    MARK_END = "\u{FDD1}".freeze

    # start: offset in the text of its section.
    Hit = Data.define(:section, :text, :start, :words) do
      def close_to?(other) = section == other.section && (start - other.start).abs < CONTEXT
    end

    def initialize(book, query, user:, whole: false)
      @book = book
      @query = query
      @user = user
      @whole = whole
    end

    # The first places with all the words close to each other, then those with some of them, in reading order.
    def locators
      together = []
      others = []
      pieces do |section, text, offset, piece, length|
        id = add(piece)
        # What starts in the overlap belongs to the next piece.
        some = hits(id, @query.any).select { |start, _| start < length }
        all = some.any? ? hits(id, @query.near).select { |start, _| start < length } : []
        list = all.any? ? together : others
        (all.presence || some).each do |start, words|
          hit = Hit.new(section:, text:, start: offset + start, words:)
          list << hit if list.size < SIZE && list.none? { it.close_to?(hit) }
        end
        break if together.size == SIZE
      end
      others.reject! { |hit| together.any? { it.close_to?(hit) } }
      [ *together, *others ].first(SIZE).sort_by { [ it.section.position, it.start ] }.map { locator(it) }
    ensure
      @index&.close
    end

    private

    # Sections in order, with the part of their text that may be shown.
    def readable
      return Books::ReadText.new(book: @book, user: @user).sections.lazy.map { [ rows[it.position], it.text ] } unless @whole

      body = BookSearchEntry.where(rowid: @book.id).pick(:body).to_s
      rows.each_value.lazy.map { [ it, body[it.text_offset, it.characters].to_s ] }
    end

    def rows = @rows ||= @book.sections.index_by(&:position)

    # Cut before spaces, never in a word. length: without the overlap.
    def pieces
      readable.each do |section, text|
        offset = 0
        cut = text.scan(/.{1,#{PIECE}}[^[:space:]]*/mo)
        cut.each_with_index do |piece, index|
          yield section, text, offset, "#{piece}#{cut[index + 1]&.slice(/\A.{0,#{OVERLAP}}[^[:space:]]*/mo)}", piece.length
          offset += piece.length
        end
      end
    end

    # [ [ offset, words ] ] of the matches of an expression in a piece.
    def hits(id, expression)
      marked = index.get_first_value("SELECT highlight(piece, 0, ?, ?) FROM piece WHERE piece MATCH ? AND rowid = ?", [ MARK_START, MARK_END, expression, id ]) or return []
      # Words that follow each other are one match.
      before, *parts = marked.gsub(/#{MARK_END}([[:space:]]+)#{MARK_START}/o, '\1').split(MARK_START, -1)
      offset = before.length
      parts.map do |part|
        words, rest = part.split(MARK_END, 2)
        [ offset, words ].tap { offset += words.length + rest.length }
      end
    end

    # A null byte would end the text for SQLite, and the text of a book can hold the marks too.
    def add(piece)
      index.execute("INSERT INTO piece (body) VALUES (?)", [ piece.tr("\0#{MARK_START}#{MARK_END}", " ") ])
      index.last_insert_row_id
    end

    # In one transaction, never committed: several times faster.
    def index
      @index ||= SQLite3::Database.new(":memory:").tap do |index|
        index.execute("CREATE VIRTUAL TABLE piece USING fts5(body, tokenize='#{BookSearchEntry::TOKENIZER}')")
        index.execute("BEGIN")
      end
    end

    # The fields the web reader writes (docs/decisions/0001-web-reader.md, section 4), without the ones of its engine.
    def locator(hit)
      finish = hit.start + hit.words.length
      { **place(hit.section, hit.start.fdiv(hit.section.characters)),
        text: { before: hit.text[[ hit.start - CONTEXT, 0 ].max...hit.start], highlight: hit.words, after: hit.text[finish, CONTEXT] } }
    end

    def place(section, progression)
      if @book.format_pdf?
        page = section.position + 1
        return { href: "publication.pdf", type: "application/pdf", locations: { position: page, fragments: [ "page=#{page}" ], totalProgression: section.start_fraction } }
      end

      { href: section.href, type: @book.format_epub? ? "application/xhtml+xml" : "text/html", title: section.title,
        locations: { progression:, totalProgression: section.start_fraction + (progression * (section.end_fraction - section.start_fraction)) } }
    end
  end
end
