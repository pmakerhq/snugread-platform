module Books
  # What a user has read of a book, and nothing past it: the only way features get the text of a book.
  # A wrong answer is a spoiler, so an uncertain position gives less text, never more:
  #
  # - Sections before the one being read are whole. The section being read stops at the top of the page on
  #   screen, found from the CFI of the web reader; without a CFI that leads to a place in the stored text
  #   (MOBI, AZW3, fixed layout, PDF page, native client) that section is left out.
  # - Position on the last page: everything.
  # - Marked as read by hand after the last reading position: everything. A book that became "read" by itself
  #   (98%) and a book read again both follow the position.
  # - No position: nothing. A position in a part the reader does not count, such as notes opened from a link,
  #   says nothing about the rest: nothing.
  # - A position that does not agree with the stored sections (file replaced since, another reading app) counts
  #   for the earliest place it can mean.
  #
  # Books without stored sections (comics, scans, DRM, not indexed yet) give nothing.
  class ReadText
    # complete: false for the section being read, whose text stops at the position.
    Section = Data.define(:position, :href, :title, :text, :complete) do
      # A printed table of contents names the chapters to come.
      def contents? = [ title, text[/\A.*$/] ].any? { _1.to_s.strip.match?(CONTENTS) }
    end
    CONTENTS = /\A(?:table of |list of )?(?:contents|illustrations)\.?\z|\A(?:table des mati[èe]res|sommaire|inhalt(?:sverzeichnis)?|[íi]ndice|indice|inhoud)\.?\z/i

    # Project Gutenberg wraps its books in a notice and a license, often in the files of the first and last chapters.
    NOTICE = /\A.*?^\*\*\* ?START OF TH(?:E|IS) PROJECT GUTENBERG EBOOK[^\n]*/mi
    LICENSE = /^\*\*\* ?END OF TH(?:E|IS) PROJECT GUTENBERG EBOOK.*/mi

    # A position known only as a share of the book was measured by another app, or in another file: pages are
    # not bytes, so this much of the book is held back.
    ESTIMATE_MARGIN = 0.05
    OPENING = 2_000
    OPENING_MINIMUM = 200
    # A long line, or one that goes on in the next: the text keeps the line breaks of the file.
    PARAGRAPH = /^(?:.{150}|.{25,}\n\p{Ll}.{25})/
    EPSILON = 1e-6

    # What the user read of the volumes before this one in its series: those they finished, one per number,
    # in order.
    def self.earlier_volumes(book:, user:)
      return [] unless book.series_id && book.series_position

      volumes = Book.browsable.where(series_id: book.series_id, series_position: ...book.series_position)
      volumes.where(id: user.read_statuses.read.select(:book_id)).in_series_order.map { new(book: _1, user:) }
             .select { _1.finished? && _1.sections.any? }.uniq { _1.book.series_position }
    end

    # What anyone may see of a book, read or not: [ section, offset in the stored text, text ] of its first
    # OPENING characters, less in a short book. It starts with the first paragraph: a title page, and the chapter
    # titles often printed under it, are left out. Nil when it has no text.
    def self.opening(book)
      body = BookSearchEntry.where(rowid: book.id).pick(:body).to_s
      limit = [ OPENING, body.length / 20 ].min
      return if limit < OPENING_MINIMUM

      book.sections.each do |row|
        break if row.text_offset > body.length / 10

        offset, text = story(row, body)
        start = text&.index(PARAGRAPH) or next
        return [ row.position, offset + start, Sentences.first(text[start..], limit).delete_suffix("…") ]
      end
      nil
    end

    # [ offset, text ] of the part of a stored section that tells the story, nil for a table of contents.
    def self.story(row, body)
      text = body[row.text_offset, row.characters].to_s
      return if Section.new(position: row.position, href: row.href, title: row.title, text:, complete: true).contents?

      start = text.match(NOTICE)&.end(0) || 0
      text = text[start..].sub(LICENSE, "")
      [ row.text_offset + start, text ] if text.present?
    end

    attr_reader :book

    def initialize(book:, user:)
      @book = book
      @user = user
    end

    # Sections with text, in reading order.
    def sections = @sections ||= read_sections

    def text = sections.map(&:text).join("\n")

    # The sections to quote or sum up: the story, without what is printed around it.
    def prose
      @prose ||= begin
        last = sections.index { _1.text.match?(LICENSE) } || -1
        sections[..last].reject(&:contents?).map { _1.with(text: _1.text.sub(NOTICE, "").sub(LICENSE, "")) }.reject { _1.text.blank? }
      end
    end

    # How many sections, from the first, were read to their end. Does not load the text.
    def complete_sections = boundary.first

    # Read to the end, and not started again since.
    def finished? = marked_as_read? || (status&.read? && progress.percentage >= ReadStatus::FINISHED_AT) || false

    # Whether a highlight is among the text read. After going back, one further on would tell, and so would its note.
    # A locator that does not agree with itself counts for the latest place it can mean.
    def passed?(highlight)
      section = sections.find { _1.href == path(highlight.locator["href"]) }
      return false unless section

      place = highlight.locator.dig("locations", "totalProgression")
      return !place.is_a?(Numeric) || place <= rows.find { _1.position == section.position }.end_fraction + EPSILON if section.complete

      place.is_a?(Numeric) && place <= fraction + EPSILON && letters(section.text).include?(letters(highlight.text))
    end

    private

    def read_sections
      complete, partial = boundary
      return [] if complete.zero? && partial.nil?

      body = BookSearchEntry.where(rowid: @book.id).pick(:body).to_s
      sections = rows.first(complete).map { |row| section(row, stored_text(body, row), complete: true) }
      sections << section(rows[complete], started_text(body, rows[complete]), complete: false) if partial
      sections.reject { _1.text.blank? }
    end

    # [ number of leading sections read to their end, whether the next one is being read at a known place ]
    def boundary
      return [ 0, nil ] if rows.empty?
      return [ rows.size, nil ] if marked_as_read?
      return [ 0, nil ] unless progress

      index = rows.index { _1.href == href }
      return [ at_end? ? rows.size : ended_before(fraction - ESTIMATE_MARGIN), nil ] unless index

      row = rows[index]
      # Not counted by the reader (linear="no"). The last page of a PDF weighs nothing either, but is a place.
      return [ 0, nil ] if row.start_fraction == row.end_fraction && !@book.format_pdf?
      return [ [ index, ended_before(fraction) ].min, nil ] unless agrees?(row)
      return [ rows.size, nil ] if at_end?

      [ index, cfi.presence ]
    end

    def rows = @rows ||= @book.sections.to_a

    def progress
      return @progress if defined?(@progress)

      @progress = @user.reading_progresses.find_by(book: @book)
    end

    def status
      return @status if defined?(@status)

      @status = @user.read_statuses.find_by(book: @book)
    end

    def marked_as_read?
      status&.read? && (progress.nil? || (status.manual? && status.updated_at > progress.read_at))
    end

    def locations = progress.locator["locations"].to_h
    def cfi = locations["cfi"]

    # A PDF locator names its page apart.
    def href = @book.format_pdf? ? "page=#{locations["position"]}" : path(progress.locator["href"])

    # Native clients may send a leading slash or percent-encoding.
    def path(href) = CGI.unescapeURIComponent(href.to_s.delete_prefix("/").split("#").first.to_s)

    def letters(text) = text.gsub(/[[:space:]\u00AD]+/, "")

    def fraction = (locations["totalProgression"] || progress.percentage).to_f
    def at_end? = fraction >= 1 - EPSILON
    def ended_before(limit) = rows.take_while { _1.end_fraction <= limit + EPSILON }.size

    # The reader's totalProgression is the end of the page on screen, progression the top of it.
    def agrees?(row)
      top = row.start_fraction + (locations["progression"].to_f * (row.end_fraction - row.start_fraction))
      fraction.between?(top - EPSILON, row.end_fraction + EPSILON)
    end

    def section(row, text, complete:) = Section.new(position: row.position, href: row.href, title: row.title, text:, complete:)

    def stored_text(body, row) = body[row.text_offset, row.characters].to_s

    # The file may have changed since the text was stored: only a beginning they share is trusted.
    def started_text(body, row)
      start = EpubCfi.text_before(TextExtractor.epub_document(@book, row.href), cfi) if @book.format_epub?
      start if start && stored_text(body, row).start_with?(start)
    end
  end
end
