require "open3"
require "timeout"
require "tmpdir"

# Finds a book's ISBN in the file itself, offline: printed in the text of its first and last pages, read
# from the back-cover barcode (zbarimg), or recognized on scanned pages (tesseract), which can also give a
# series position as a search hint. Pure like the extractors: reads the file, never the database.
# zbarimg, tesseract and pdftoppm are optional: a missing one skips its step with a log line. Every command
# runs without a shell and is killed after its timeout; any failure gives nil, never an error.
module Identification
  # evidence: "isbn_text", "isbn_barcode" or "ocr" (the metadata source of the ISBN); position: OCR hint.
  Result = Data.define(:isbn, :evidence, :position)

  TEXT_CHUNKS = 3
  BARCODE_PAGES = [ -1, -2, 0 ].freeze
  OCR_PAGES = [ 0, 1, 2, -2, -1 ].freeze
  PAGE_SIDE = 1600
  TIMEOUTS = { "pdftoppm" => 30, "zbarimg" => 10, "tesseract" => 20 }.freeze
  OCR_LANGUAGES = %w[ fra eng ].freeze

  module_function

  # Every source that can identify a book on this server, by its name in Book#metadata_sources.
  def sources
    [ "isbn_text", ("isbn_barcode" if available?("zbarimg")), ("ocr" if available?("tesseract")), "cover_match",
      *Enrichment::Run::PROVIDERS.keys, ("ai" if Setting.ai_identification?) ].compact
  end

  def call(book)
    isbn = IsbnText.find(text_chunks(book))
    return Result.new(isbn:, evidence: "isbn_text", position: nil) if isbn
    return unless book.comic_like?

    Dir.mktmpdir("snugread-identify") do |dir|
      pages = Pages.new(book, dir)
      isbn = barcode(pages)
      next Result.new(isbn:, evidence: "isbn_barcode", position: nil) if isbn

      texts = ocr(pages)
      isbn = IsbnText.find(texts)
      position = texts.filter_map { IsbnText.position(_1) }.first
      Result.new(isbn:, evidence: "ocr", position: (position unless isbn)) if isbn || position
    end
  rescue StandardError => e
    Rails.logger.warn("Identification failed for book #{book.id}: #{e.class}: #{e.message.truncate(200)}")
    nil
  end

  # First and last TEXT_CHUNKS chunks (EPUB spine documents, PDF pages): copyright pages live there.
  def text_chunks(book)
    first = []
    last = []
    Books::TextExtractor.each_chunk(book, edges: TEXT_CHUNKS) do |text|
      next first << text if first.size < TEXT_CHUNKS

      last << text
      last.shift if last.size > TEXT_CHUNKS
    end
    first + last
  end

  def barcode(pages)
    return skipped("zbarimg", "barcode") unless available?("zbarimg")

    pages.indexes(BARCODE_PAGES).each do |index|
      out = (path = pages.path(index)) && run("zbarimg", "--quiet", "--raw", "-Sdisable", "-Sean13.enable", "-Sisbn13.enable", path)
      isbn = out.to_s.split.find { _1.start_with?("978", "979") }&.then { Extractors::Isbn.normalize(_1) }
      return isbn if isbn
    end
    nil
  end

  def ocr(pages)
    return skipped("tesseract", "OCR") || [] unless available?("tesseract")

    installed = run("tesseract", "--list-langs").to_s.lines.drop(1).map(&:strip)
    languages = (OCR_LANGUAGES & installed).join("+").presence || "eng"
    pages.indexes(OCR_PAGES).filter_map { (path = pages.path(_1)) && run("tesseract", path, "stdout", "-l", languages) }
  end

  def available?(command) = ENV["PATH"].to_s.split(File::PATH_SEPARATOR).any? { File.executable?(File.join(_1, command)) }

  def skipped(command, step)
    Rails.logger.info("Identification: #{command} not installed, #{step} step skipped")
    nil
  end

  # Standard output of a successful run, or nil (not installed, failed, timed out).
  def run(*command)
    return unless available?(command.first)

    Open3.popen3(*command.map(&:to_s)) do |stdin, stdout, stderr, wait|
      stdin.close
      out = Thread.new { stdout.read }
      Thread.new { stderr.read } # drained so a full pipe never stalls the command
      begin
        status = Timeout.timeout(TIMEOUTS.fetch(command.first, 30)) { wait.value }
      rescue Timeout::Error
        Process.kill("KILL", wait.pid) rescue nil
        Rails.logger.warn("Identification: #{command.first} timed out")
        return nil
      end
      out.value if status.success?
    end
  rescue SystemCallError
    nil
  end

  # Pages of a comic archive or scanned PDF as PNG files in dir, at most PAGE_SIDE pixels, rendered once.
  class Pages
    def initialize(book, dir)
      @book = book
      @dir = dir
      @paths = {}
    end

    # Positions (negative from the end) to distinct page indexes inside the book.
    def indexes(positions) = positions.map { _1.negative? ? _1 + count : _1 }.select { _1.between?(0, count - 1) }.uniq

    def path(index) = @paths.fetch(index) { @paths[index] = render(index) }

    private

    def comic? = %w[ cbz cbr ].include?(@book.format)
    def archive = @archive ||= Extractors::ComicArchive.for(@book.absolute_path)
    def count = @count ||= comic? ? archive.pages.size : @book.page_count.to_i

    def render(index)
      file = File.join(@dir, "page-#{index}.png")
      if comic?
        Vips::Image.thumbnail_buffer(archive.read_page(archive.pages[index]), PAGE_SIDE, height: PAGE_SIDE, size: :down).write_to_file(file)
      else
        Identification.run("pdftoppm", "-f", index + 1, "-l", index + 1, "-singlefile", "-png", "-gray", "-scale-to", PAGE_SIDE, @book.absolute_path, file.delete_suffix(".png"))
      end
      file if File.file?(file)
    rescue Extractors::UnreadableFile, Vips::Error => e
      Rails.logger.warn("Identification: page #{index + 1} of book #{@book.id} skipped: #{e.class}")
      nil
    end
  end
end
