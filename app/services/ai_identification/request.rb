require "open3"
require "timeout"
require "tmpdir"

module AiIdentification
  # The one place that decides what leaves the server about a book: up to MAX_IMAGES JPEG images we
  # re-encode ourselves (the cover; for comics and PDFs the first pages, so the title and copyright
  # pages are seen) at LONG_SIDE pixels so printed text stays legible, and as text only the relative
  # path and the current metadata values, as possibly wrong hints. Never the file, never its text.
  # Nothing is written next to the book; a page that cannot be read is skipped.
  class Request
    MAX_IMAGES = 4
    LONG_SIDE = 1024
    RENDER_TIMEOUT = 30

    attr_reader :book

    def initialize(book)
      @book = book
    end

    def images = @images ||= pages.filter_map { jpeg(_1) }.first(MAX_IMAGES)

    def text = "Hints (possibly wrong):\n#{JSON.pretty_generate(hints)}"

    private

    def hints
      {
        path: book.relative_path, format: book.format, title: book.title, authors: book.authors.map(&:name),
        series: book.series&.name, series_position: book.series_position_label, language: book.language,
        publisher: book.publisher, isbn: book.isbn
      }.compact_blank
    end

    # Raw image bytes of the first pages, in order.
    def pages
      case book.format
      when "cbz", "cbr" then comic_pages
      when "pdf" then pdf_pages
      else [ cover ].compact # reflowable books: the cover only, pages are never rendered
      end
    rescue StandardError => e
      Rails.logger.warn("[AiIdentification] pages of book #{book.id} not read: #{e.class}")
      [ cover ].compact
    end

    def comic_pages
      archive = Extractors::ComicArchive.for(book.absolute_path)
      archive.pages.first(MAX_IMAGES).map { archive.read_page(_1) }
    end

    # pdftoppm (Poppler, already used for covers): argument array, no shell, killed after RENDER_TIMEOUT.
    def pdf_pages
      Dir.mktmpdir("snugread-identify") do |dir|
        Open3.popen3("pdftoppm", "-f", "1", "-l", MAX_IMAGES.to_s, "-jpeg", "-scale-to", LONG_SIDE.to_s, book.absolute_path.to_s, File.join(dir, "page")) do |stdin, stdout, stderr, wait|
          stdin.close
          drain = [ stdout, stderr ].map { |io| Thread.new { io.read } }
          Timeout.timeout(RENDER_TIMEOUT) { wait.value }
          drain.each(&:join)
        rescue Timeout::Error
          Process.kill("KILL", wait.pid) rescue nil
        end
        Dir.glob(File.join(dir, "page*.jpg")).sort.map { File.binread(_1) }
      end
    end

    def cover = (book.cover.download if book.cover.attached?)

    # Any image to a JPEG whose long side is at most LONG_SIDE; nil when it is not an image.
    def jpeg(bytes)
      Vips::Image.thumbnail_buffer(bytes, LONG_SIDE, height: LONG_SIDE, size: :down).write_to_buffer(".jpg", Q: 80, strip: true)
    rescue Vips::Error
      nil
    end
  end
end
