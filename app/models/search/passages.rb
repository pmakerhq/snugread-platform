module Search
  # Where the words of an exact search are in the text of a book, as Readium locators: the text around them is what to show
  # and the anchor that opens the book there (docs/decisions/0004-text-anchor.md).
  #
  # Same rule as the search in the open book: only what this user has read (Books::ReadText), unless they ask for the whole book.
  class Passages
    SIZE = 3
    CONTEXT = 200
    MARKS = "#{BookSearchEntry::MARK_START}#{BookSearchEntry::MARK_END}".freeze

    # start: offset in the stored text.
    Hit = Data.define(:start, :words)

    def initialize(book, expression, user:, whole: false)
      @book = book
      @expression = expression
      @user = user
      @whole = whole
    end

    # The places with the most different words of the query, in reading order.
    def locators
      return [] if readable.empty?

      marked = BookSearchEntry.marked_body(@book.id, @expression) or return []
      # Words that follow each other are one match.
      marked = marked.gsub(/#{BookSearchEntry::MARK_END}([[:space:]]+)#{BookSearchEntry::MARK_START}/o, '\1')
      @text = marked.delete(MARKS)
      best(hits(marked)).map { locator(it) }
    end

    private

    # [ section, number of characters from its start that may be shown ]
    def readable
      @readable ||= begin
        read = Books::ReadText.new(book: @book, user: @user).sections.to_h { [ it.position, it.text.length ] } unless @whole
        @book.sections.filter_map do |section|
          characters = @whole ? section.characters : read[section.position]
          [ section, characters ] if characters.to_i.positive?
        end
      end
    end

    def hits(marked)
      before, *parts = marked.split(BookSearchEntry::MARK_START, -1)
      offset = before.delete(MARKS).length
      parts.filter_map do |part|
        words, rest = part.split(BookSearchEntry::MARK_END, 2)
        start = offset
        offset += words.to_s.length + rest.to_s.delete(MARKS).length
        Hit.new(start:, words:) if words.present? && section_at(start, words.length)
      end
    end

    def section_at(start, length)
      after = readable.bsearch_index { |section, _| section.text_offset > start } || readable.size
      section, characters = readable[after - 1] if after.positive?
      section if section && start + length <= section.text_offset + characters
    end

    def best(hits)
      ranked = hits.each_with_index.sort_by { |_, index| [ -different_words(hits, index), index ] }.map(&:first)
      ranked.each_with_object([]) do |hit, chosen|
        break chosen if chosen.size == SIZE

        chosen << hit if chosen.none? { (it.start - hit.start).abs < CONTEXT }
      end.sort_by(&:start)
    end

    def different_words(hits, index)
      start = hits[index].start
      hits[index..].lazy.take_while { it.start < start + CONTEXT }.flat_map { it.words.downcase.split }.to_a.uniq.size
    end

    # The fields the web reader writes (docs/decisions/0001-web-reader.md, section 4), without the ones of its engine.
    def locator(hit)
      section = section_at(hit.start, hit.words.length)
      characters = readable.assoc(section).last
      text = @text[section.text_offset, characters]
      start = hit.start - section.text_offset
      finish = start + hit.words.length
      { **place(section, start.fdiv(section.characters)),
        text: { before: text[[ start - CONTEXT, 0 ].max...start], highlight: hit.words, after: text[finish, CONTEXT] } }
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
