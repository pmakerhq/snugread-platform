require "open3"
require "timeout"
require "tmpdir"

module Extractors
  # Reads the document info dictionary and page count of a PDF with pdf-reader, and renders page 1
  # as the cover with Poppler's pdftoppm (argument array, no shell, killed after COVER_TIMEOUT).
  # A cover failure never fails the book: metadata is kept and the cover stays nil.
  #
  # ponytail: info dictionary only (no XMP); PDFDocEncoding is decoded as Windows-1252, which
  # differs from it only in a handful of rarely used code points.
  class Pdf
    COVER_TIMEOUT = 30
    COVER_WIDTH = 1200
    JUNK_VALUES = /\A(untitled|unknown|anonymous|\(?(null|none)\)?)\z|\AMicrosoft (Word|Excel|PowerPoint) - |\.(doc|docx|indd|pdf|tex)\z/i

    def self.call(path) = new(path).call

    def initialize(path)
      @path = path.to_s
    end

    def call
      reader = PDF::Reader.new(@path)
      info = reader.info
      Result.new(
        title: text(info[:Title]),
        authors: split(text(info[:Author]), /;/).map { { name: SortName.display_person(_1), sort_name: SortName.person(_1), role: "author" } },
        description: text(info[:Subject], junk: false),
        subjects: split(text(info[:Keywords], junk: false), /[,;]/).uniq(&:downcase),
        # Low confidence: the creation date is rarely the publication date.
        published_on: creation_date(info[:CreationDate]),
        page_count: reader.page_count,
        cover: render_cover
      )
    rescue PDF::Reader::EncryptedPDFError
      raise DrmProtected.new(:pdf_encrypted)
    rescue PDF::Reader::MalformedPDFError, PDF::Reader::UnsupportedFeatureError, PDF::Reader::InvalidPageError,
           NoMethodError, TypeError, ArgumentError, SystemStackError
      raise UnreadableFile.new(:pdf_malformed)
    end

    private

    def split(value, separator) = value.to_s.split(separator).filter_map { Extractors.clean(_1) }

    # Decodes a PDF text string and blanks producer junk ("Microsoft Word - foo.docx", "untitled"...).
    def text(raw, junk: true)
      value = Extractors.clean(decode(raw))
      value unless junk && value&.match?(JUNK_VALUES)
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

    # "D:20010101120000+01'00'", "D:2001" => Date; junk, years before 1900 and future dates => nil.
    def creation_date(raw)
      year, month, day = decode(raw).match(/\A\s*(?:D:)?(\d{4})(\d{2})?(\d{2})?/)&.captures&.map { _1&.to_i }
      return unless year && year >= 1900

      date = Date.new(year, month || 1, day || 1)
      date unless date > Date.current
    rescue Date::Error
      nil
    end

    def render_cover
      Dir.mktmpdir("snugread-pdf") do |dir|
        prefix = File.join(dir, "cover")
        _out, err, status = run_pdftoppm(prefix)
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

    def run_pdftoppm(prefix)
      Open3.popen3("pdftoppm", "-f", "1", "-l", "1", "-singlefile", "-png", "-scale-to", COVER_WIDTH.to_s, @path, prefix) do |stdin, stdout, stderr, wait|
        stdin.close
        err = Thread.new { stderr.read.byteslice(0, 10_000) } # drain fully: a full pipe would stall pdftoppm until the timeout
        begin
          Timeout.timeout(COVER_TIMEOUT) { wait.value }
        rescue Timeout::Error
          Process.kill("KILL", wait.pid) rescue nil
          return [ nil, "pdftoppm timed out", nil ]
        end
        [ stdout.read(10_000), err.value, wait.value ]
      end
    rescue SystemCallError => e # pdftoppm not installed
      [ nil, e.message, nil ]
    end
  end
end
