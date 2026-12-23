module Koreader
  # Converts between what KOReader calls a position (`progress`: a page number, or an XPointer of CREngine)
  # and the locators of SnugRead (docs/decisions/0001-web-reader.md, section 4). When only the percentage
  # can be read, the percentage is what is kept.
  module Place
    module_function

    # [ locator, percentage ] of a position sent by a device.
    def to_locator(book, progress, percentage)
      return page_locator(book, progress, percentage) unless book.reflowable?

      locations = locate(book) { it.locations(progress) }
      return [ { "locations" => { "totalProgression" => percentage } }, percentage ] unless locations

      # The last page is the end, whatever the text left on it: this is what marks a book as read.
      [ locations.merge("type" => "application/xhtml+xml"), percentage >= 1 ? 1.0 : locations.dig("locations", "totalProgression") ]
    end

    # [ progress, percentage ] KOReader can open. A nil progress means no answer: KOReader opens page 1
    # for an XPointer it does not find, and stops on a missing one.
    def from_locator(book, locator, percentage)
      return page_progress(book, locator, percentage) unless book.reflowable?

      [ locate(book) { it.xpointer(locator, percentage) }, percentage ]
    end

    # MOBI and AZW3 have no spine to compare with: KOReader sees one long document.
    def locate(book, &)
      return unless book.format_epub? && (path = book.readable_path)

      EpubPlaces.open(path, &)
    rescue Epub::Package::Error, SystemCallError => e
      Rails.logger.warn("Koreader::Place: book #{book.id}: #{e.class}: #{e.message.truncate(200)}")
      nil
    end

    # The page is the place. The percentage stays as reported: readers do not all count the first page alike.
    def page_locator(book, progress, percentage)
      page = Integer(progress, 10, exception: false)
      return [ { "locations" => { "totalProgression" => percentage } }, percentage ] unless page

      page = page.clamp(1, book.page_count.to_i.positive? ? book.page_count : nil)
      locations = { "progression" => 0, "totalProgression" => percentage, "position" => page }
      locations["fragments"] = [ "page=#{page}" ] if book.format_pdf?
      [ { "href" => ("publication.pdf" if book.format_pdf?), "type" => ("application/pdf" if book.format_pdf?), "locations" => locations }.compact, percentage ]
    end

    # Without a page, the percentage gives it, within one page.
    def page_progress(book, locator, percentage)
      count = book.page_count.to_i
      page = locator.dig("locations", "position")
      page = (percentage * count).round unless page.is_a?(Integer) || count.zero?
      return unless page

      count.positive? ? [ page.clamp(1, count).to_s, page.clamp(1, count).fdiv(count) ] : [ page.to_s, percentage ]
    end
  end
end
