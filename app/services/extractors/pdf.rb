require "open3"
require "timeout"
require "tmpdir"

module Extractors
  # Reads the document info dictionary and page count of a PDF with pdf-reader, and renders page 1
  # as the cover with Poppler's pdftoppm (argument array, no shell, killed after TOOL_TIMEOUT).
  # A cover failure never fails the book: metadata is kept and the cover stays nil.
  #
  # A damaged cross-reference table (startxref off the real table, common in files rewritten by
  # some tools) stops pdf-reader but not Poppler, which rebuilds it like most viewers: pdfinfo then
  # reads the same fields and the result carries the pdf_malformed warning. Only a file Poppler
  # cannot open either is unreadable.
  #
  # ponytail: info dictionary only (no XMP); PDFDocEncoding is decoded as Windows-1252, which
  # differs from it only in a handful of rarely used code points.
  class Pdf
    TOOL_TIMEOUT = 30
    COVER_WIDTH = 1200

    def self.call(path) = new(path).call

    def initialize(path)
      @path = path.to_s
    end

    # Runs a command (argument array, no shell), killed after `timeout` seconds. Returns
    # [stdout, stderr, status]; status is nil when the tool is missing or timed out.
    def self.run(*command, timeout: TOOL_TIMEOUT)
      Open3.popen3(*command) do |stdin, stdout, stderr, wait|
        stdin.close
        # Both pipes drained in threads: a full pipe would stall the tool until the timeout.
        out = Thread.new { stdout.read }
        err = Thread.new { stderr.read.byteslice(0, 10_000) }
        begin
          Timeout.timeout(timeout) { wait.value }
        rescue Timeout::Error
          Process.kill("KILL", wait.pid) rescue nil
          return [ nil, "#{command.first} timed out", nil ]
        end
        [ out.value, err.value, wait.value ]
      end
    rescue SystemCallError => e # tool not installed
      [ nil, e.message, nil ]
    end

    def call
      reader = PDF::Reader.new(@path)
      build(reader.info, reader.page_count)
    rescue PDF::Reader::EncryptedPDFError
      raise DrmProtected.new(:pdf_encrypted)
    rescue PDF::Reader::MalformedPDFError
      poppler_fallback
    rescue PDF::Reader::UnsupportedFeatureError, PDF::Reader::InvalidPageError, NoMethodError, TypeError, ArgumentError, SystemStackError
      raise UnreadableFile.new(:pdf_malformed)
    end

    private

    def build(info, page_count, warning: nil)
      Result.new(
        title: text(info[:Title]),
        authors: split(text(info[:Author]), /;/).map { { name: SortName.display_person(_1), sort_name: SortName.person(_1), role: "author" } },
        description: text(info[:Subject], junk: false),
        subjects: split(text(info[:Keywords], junk: false), /[,;]/).uniq(&:downcase),
        # No published_on: CreationDate is when the file (often a scan) was made, not the book.
        page_count:,
        cover: render_cover,
        warning:,
        software: [ text(info[:Creator], junk: false), text(info[:Producer], junk: false) ].compact
      )
    end

    # ponytail: pdfinfo prints one "Key: value" line per field, so a multi-line Subject keeps its
    # first line only; read XMP or repair the file (PdfRepairJob) when that matters.
    def poppler_fallback
      out, err, status = self.class.run("pdfinfo", "-enc", "UTF-8", @path)
      unless status&.success?
        raise DrmProtected.new(:pdf_encrypted) if err.to_s.match?(/Incorrect password/i)

        raise UnreadableFile.new(:pdf_malformed)
      end

      info = out.force_encoding("UTF-8").scrub.scan(/^(Title|Author|Subject|Keywords|Creator|Producer|Pages):[ \t]*(.*)$/).to_h.transform_keys(&:to_sym)
      Rails.logger.info("[Extractors::Pdf] #{File.basename(@path)}: broken cross-reference table, read with Poppler")
      build(info, info[:Pages].to_i, warning: :pdf_malformed)
    end

    def split(value, separator) = value.to_s.split(separator).filter_map { Extractors.clean(_1) }

    # Decodes a PDF text string and blanks producer junk ("Microsoft Word - foo.docx", "untitled"...).
    def text(raw, junk: true)
      value = Extractors.clean(decode(raw))
      value unless junk && Extractors.junk_title?(value)
    end

    def decode(raw)
      bytes = raw.to_s.b
      if bytes.start_with?("\xFE\xFF".b) then bytes.byteslice(2..).force_encoding("UTF-16BE").encode("UTF-8", invalid: :replace, undef: :replace)
      elsif bytes.start_with?("\xFF\xFE".b) then bytes.byteslice(2..).force_encoding("UTF-16LE").encode("UTF-8", invalid: :replace, undef: :replace)
      else
        bytes = bytes.delete_prefix("\xEF\xBB\xBF".b)
        utf8 = bytes.dup.force_encoding("UTF-8")
        utf8.valid_encoding? ? utf8 : bytes.force_encoding("Windows-1252").encode("UTF-8", invalid: :replace, undef: :replace)
      end
    end

    def render_cover
      Dir.mktmpdir("snugread-pdf") do |dir|
        prefix = File.join(dir, "cover")
        _out, err, status = self.class.run("pdftoppm", "-f", "1", "-l", "1", "-singlefile", "-png", "-scale-to", COVER_WIDTH.to_s, @path, prefix)
        png = "#{prefix}.png"
        unless status&.success? && File.file?(png)
          Rails.logger.warn("[Extractors::Pdf] cover not rendered for #{File.basename(@path)}: #{err.to_s.strip.truncate(200).presence || 'pdftoppm failed'}")
          return nil
        end

        bytes = File.binread(png)
        return nil unless Marcel::MimeType.for(StringIO.new(bytes)) == "image/png"

        { io: StringIO.new(bytes), filename: "cover.png", content_type: "image/png" }
      end
    end
  end
end
