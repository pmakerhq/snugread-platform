module Epub
  # Where things are inside an opened Epub::Package: the OPF, the XML entries worth checking
  # and the table-of-contents documents. Entries are decoded with Epub::Text.
  class Layout
    XML_OPTIONS = Nokogiri::XML::ParseOptions::RECOVER | Nokogiri::XML::ParseOptions::NONET
    XML_TYPES = %w[ application/xhtml+xml application/x-dtbncx+xml text/html ].freeze
    NCX_TYPE = "application/x-dtbncx+xml".freeze

    TocDocument = Data.define(:path, :kind) # kind: :ncx or :nav

    attr_reader :package

    def initialize(package)
      @package = package
    end

    # Archive path of the OPF: container.xml names it, else the first .opf.
    def opf_path
      @opf_path ||= begin
        from_container = package.include?("META-INF/container.xml") &&
          parse(package.read("META-INF/container.xml")).at_xpath("//*[local-name()='rootfile']/@full-path")&.value
        path = from_container.presence
        path = nil unless path && package.include?(path)
        path || package.names.find { _1.downcase.end_with?(".opf") } || raise(Package::Error, "no package document")
      end
    end

    # Manifest items as { href:, path:, type:, properties: }; path is the archive entry (nil when absent).
    def items
      @items ||= parse(package.read(opf_path)).xpath("//*[local-name()='manifest']/*[local-name()='item']").filter_map do |item|
        href = item["href"].to_s
        next if href.empty?

        { id: item["id"], href:, type: item["media-type"].to_s, properties: item["properties"].to_s.split,
          path: find(href, from: opf_path) }
      end
    end

    # Entries that are XML documents: the OPF, the NCX and the (X)HTML content, in archive order.
    def xml_entries
      wanted = [ opf_path, *items.select { XML_TYPES.include?(_1[:type]) }.filter_map { _1[:path] } ]
      package.names.select { wanted.include?(_1) }
    end

    def toc_documents
      ncx = items.select { _1[:type] == NCX_TYPE }.filter_map { _1[:path] }.map { TocDocument.new(_1, :ncx) }
      nav = items.select { _1[:properties].include?("nav") }.filter_map { _1[:path] }.map { TocDocument.new(_1, :nav) }
      (ncx + nav).uniq
    end

    def parse(bytes)
      Nokogiri::XML(Text.to_utf8(bytes).first, nil, "UTF-8", XML_OPTIONS)
    end

    # Archive entry for an href relative to `from`: as written, then percent-decoded; nil when absent
    # or when it would leave the archive.
    def find(href, from:)
      path = href.to_s.sub(/[#?].*\z/m, "")
      return if path.empty? || path.match?(%r{\A[a-z][a-z0-9+.-]*:}i)

      base = path.start_with?("/") ? Pathname("") : Pathname(from).dirname
      [ path, URI::DEFAULT_PARSER.unescape(path) ].uniq.each do |candidate|
        joined = base.join(candidate.delete_prefix("/")).cleanpath.to_s
        return if joined.start_with?("..")
        return joined if package.include?(joined)
      end
      nil
    end
  end
end
