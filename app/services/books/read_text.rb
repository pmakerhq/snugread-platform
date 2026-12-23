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
    Section = Data.define(:position, :href, :title, :text, :complete)

    # A position known only as a share of the book was measured by another app, or in another file: pages are
    # not bytes, so this much of the book is held back.
    ESTIMATE_MARGIN = 0.05
    EPSILON = 1e-6

    def initialize(book:, user:)
      @book = book
      @user = user
    end

    # Sections with text, in reading order.
    def sections = @sections ||= read_sections

    def text = sections.map(&:text).join("\n")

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

    def marked_as_read?
      status = @user.read_statuses.find_by(book: @book)
      status&.read? && (progress.nil? || (status.manual? && status.updated_at > progress.updated_at))
    end

    def locations = progress.locator["locations"].to_h
    def cfi = locations["cfi"]

    # Native clients may send a leading slash or percent-encoding. A PDF locator names its page apart.
    def href
      return "page=#{locations["position"]}" if @book.format_pdf?

      CGI.unescapeURIComponent(progress.locator["href"].to_s.delete_prefix("/").split("#").first.to_s)
    end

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
