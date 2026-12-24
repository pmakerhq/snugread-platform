require "zip"

module Epub
  # Converts a MOBI or AZW3 book into an EPUB with KindleUnpack (vendor/kindleunpack, a separate Python process) and
  # packs its output. KF8 content comes out as an EPUB tree; MOBI 6 content as a single HTML page, whose Kindle markup
  # is turned into XHTML and CSS. Pages that are not well-formed are rewritten: readers parse them as XML.
  # The book is hostile: the tool runs without shell or inherited environment, under time, CPU, memory and file size
  # limits, in a disposable directory. DRM is reported, never removed.
  class MobiConverter
    TOOL_DIR = Rails.root.join("vendor/kindleunpack")
    TIMEOUT = 120
    MAX_BYTES = 500.megabytes
    MAX_MEMORY = 2.gigabytes
    TIME = Zip::DOSTime.new(2020, 1, 1) # fixed, so that the same content gives the same checksum
    XHTML = "http://www.w3.org/1999/xhtml".freeze
    OPF = { "opf" => "http://www.idpf.org/2007/opf" }.freeze
    # A self-closed tag HTML does not know as empty (<a id="x"/>): an HTML parser would leave it open.
    SELF_CLOSED = %r{<(?!(?:area|base|br|col|embed|hr|img|input|link|meta|source|track|wbr)\b)([a-z][\w:]*)(\s[^<>]*)?/>}i
    XML_NAME = /\A[A-Za-z_][\w.-]*\z/
    XML_FORBIDDEN = /[^\u0009\u000A\u000D\u0020-\uD7FF\uE000-\uFFFD\u{10000}-\u{10FFFF}]/
    CONTAINER = <<~XML.freeze
      <?xml version="1.0" encoding="UTF-8"?>
      <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
        <rootfiles><rootfile full-path="content.opf" media-type="application/oebps-package+xml"/></rootfiles>
      </container>
    XML

    def self.call(book, target) = new(book.readable_path || raise(Errno::ENOENT), target).call

    def initialize(source, target)
      @source = source
      @target = target.to_s
    end

    def call
      @header = File.open(@source, "rb") { Extractors::Mobi::Header.new(Extractors::Mobi::PalmDb.new(_1).record_zero) }
      raise Extractors::DrmProtected if @header.drm?

      Dir.mktmpdir("unpack-", File.dirname(@target)) do |dir|
        @dir = Pathname(dir)
        File.symlink(@source, @dir.join("book.mobi")) # a neutral name: the tool derives its output names from it
        raise unreadable unless run("kindleunpack.py", "--epub_version=A", "book.mobi", "out")

        pack(kf8_tree || mobi6_tree)
      end
    end

    private

    def unreadable = Extractors::UnreadableFile.new(:mobi_malformed)

    def kf8_tree
      root = @dir.join("out/mobi8")
      root if root.join("META-INF/container.xml").file?
    end

    def mobi6_tree
      root = @dir.join("out/mobi7")
      page = root.join("book.html")
      raise unreadable unless page.file?

      page.write(@header.decode(page.binread))
      # Kindle attributes (indents, margins, font sizes) become CSS. Without it the text is still complete.
      converted = root.join("book_converted.html")
      converted.rename(page) if run("mobiml2xhtml.py", "out/mobi7/book.html") && converted.file?
      fix_package(root)
      root.join("META-INF").mkpath
      root.join("META-INF/container.xml").write(CONTAINER)
      root
    end

    # The package describes the page as text/html and does not know the stylesheet.
    def fix_package(root)
      path = root.join("content.opf")
      doc = parse_xml(path.read) or raise unreadable
      doc.at_xpath("//opf:item[@href='book.html']", OPF)&.set_attribute("media-type", "application/xhtml+xml")
      if root.join("styles.css").file?
        doc.at_xpath("//opf:manifest", OPF)&.add_child(%(<item id="styles" media-type="text/css" href="styles.css"/>))
      end
      path.write(doc.to_xml)
    end

    def pack(root)
      files = root.glob("**/*").select { _1.file? && !_1.symlink? && _1.extname != ".epub" && _1.basename.to_s != "mimetype" }.sort
      raise Extractors::UnreadableFile, :conversion_too_large if files.sum(&:size) > MAX_BYTES

      Zip::OutputStream.open(@target, suppress_extra_fields: :zip64) do |zip|
        put(zip, "mimetype", "application/epub+zip", Zip::Entry::STORED)
        files.each do |file|
          put(zip, file.relative_path_from(root).to_s, file.extname.match?(/\A\.x?html\z/) ? well_formed(file.read) : file.binread)
        end
      end
    end

    def put(zip, name, bytes, method = Zip::Entry::DEFLATED)
      zip.put_next_entry(Zip::Entry.new("", name, compression_method: method, size: bytes.bytesize, time: TIME))
      zip.write(bytes)
    end

    def parse_xml(text)
      Nokogiri::XML(text) { _1.strict.nonet }
    rescue Nokogiri::XML::SyntaxError
      nil
    end

    def well_formed(html)
      html = html.scrub.gsub(XML_FORBIDDEN, "")
      root = parse_xml(html)&.root
      return html if root&.namespace&.href == XHTML
      return html.sub("<html", %(<html xmlns="#{XHTML}")) if root&.name == "html"

      doc = Nokogiri::HTML5(html.gsub(SELF_CLOSED, '<\1\2></\1>'), max_tree_depth: 1000, max_errors: 0)
      doc.xpath("//*").each do |node|
        node.name = "span" unless node.name.match?(XML_NAME)
        node.attribute_nodes.each { |attribute| attribute.remove unless attribute.namespace || attribute.node_name.match?(XML_NAME) }
      end
      %(<?xml version="1.0" encoding="utf-8"?>\n<!DOCTYPE html>\n#{doc.root.to_xhtml(encoding: "UTF-8")})
    rescue ArgumentError # nested deeper than any real book
      raise unreadable
    end

    # True when the script succeeded. Python runs isolated (-I) and writes nothing next to the scripts (-B).
    def run(script, *arguments)
      pid = Process.spawn({ "PATH" => ENV["PATH"], "LANG" => "C.UTF-8" }, "python3", "-I", "-B", "-X", "utf8", TOOL_DIR.join(script).to_s, *arguments,
                          chdir: @dir.to_s, unsetenv_others: true, in: File::NULL, out: File::NULL, err: File::NULL, **limits)
      waiter = Process.detach(pid)
      unless waiter.join(TIMEOUT)
        begin
          Process.kill("KILL", pid)
        rescue Errno::ESRCH
          nil # it just finished
        end
        waiter.join
        raise Extractors::UnreadableFile, :conversion_timeout
      end
      waiter.value.success?
    rescue Errno::ENOENT
      raise Extractors::UnreadableFile, :conversion_tool_missing
    end

    # macOS refuses a memory limit; production runs on Linux.
    def limits
      { rlimit_cpu: TIMEOUT.ceil, rlimit_fsize: MAX_BYTES, rlimit_core: 0 }.tap { _1[:rlimit_as] = MAX_MEMORY if RUBY_PLATFORM.include?("linux") }
    end
  end
end
