module Epub
  # Fixes what Epub::Diagnosis finds, without guessing: text encoding, table-of-contents links and
  # a missing language (only when one is given). Writes a new archive to `output`; the source is
  # never touched. Returns { fixes:, remaining: } as arrays of Epub::Issue, `remaining` being a
  # fresh diagnosis of the result.
  class Repair
    DC = "http://purl.org/dc/elements/1.1/".freeze

    def self.call(path, output:, language: nil) = new(path, output:, language:).call

    def initialize(path, output:, language: nil)
      @path = path
      @output = output
      @language = language.presence
      @texts = {}
      @fixes = []
    end

    def call
      Package.open(@path) do |package|
        @package = package
        @layout = Layout.new(package)
        fix_encodings
        fix_tables_of_contents
        fix_language
        @texts.each { |name, text| package.replace(name, text) }
        package.write(@output)
      end
      { fixes: @fixes, remaining: Diagnosis.call(@output) }
    end

    private

    # Current text of an entry, in UTF-8.
    def text(name) = @texts[name] || Text.to_utf8(@package.read(name)).first
    def parse(name) = Nokogiri::XML(text(name), nil, "UTF-8", Layout::XML_OPTIONS)
    def fixed(code, entry, detail) = @fixes << Issue.new(code, entry, detail)

    def fix_encodings
      @layout.xml_entries.each do |name|
        bytes = @package.read(name)
        next unless Text.problem(bytes)

        converted, source = Text.to_utf8(bytes)
        @texts[name] = Text.declare_utf8(converted)
        fixed("encoding_declaration", name, "converted from #{source} to UTF-8")
      end
    end

    def fix_tables_of_contents
      links = TocLinks.new(@layout)
      @layout.toc_documents.each do |toc|
        doc = parse(toc.path)
        before = @fixes.size
        removed = false
        Toc.each_link(doc, toc.kind).each do |node, attribute|
          check = links.check(node[attribute], from: toc.path)
          case check.status
          when :fixable
            repoint(node, attribute, toc, links.href_for(check.target, toc.path, fragment: check.fragment))
          when :bad_fragment
            repoint(node, attribute, toc, links.href_for(check.target, toc.path))
          when :missing
            fixed("broken_toc_link", toc.path, "removed entry #{node[attribute]}")
            removed = true
            remove_entry(node, toc.kind)
          end
        end
        renumber(doc) if removed && toc.kind == :ncx
        @texts[toc.path] = doc.to_xml(encoding: "UTF-8") if @fixes.size > before
      end
    end

    def repoint(node, attribute, toc, href)
      fixed("broken_toc_link", toc.path, "#{node[attribute]} -> #{href}")
      node[attribute] = href
    end

    # The entry's children move up one level in its place.
    def remove_entry(node, kind)
      entry = kind == :ncx ? node.parent : (node.ancestors.find { _1.name == "li" } || node)
      children = kind == :ncx ? entry.xpath("*[local-name()='navPoint']") : entry.xpath("*[local-name()='ol' or local-name()='ul']/*[local-name()='li']")
      children.each { entry.add_previous_sibling(_1) }
      entry.remove
    end

    # playOrder follows document order; consecutive entries with the same target share a number.
    def renumber(doc)
      order = 0
      previous = nil
      doc.xpath("//*[local-name()='navPoint']").each do |point|
        next unless point["playOrder"]

        src = point.at_xpath("*[local-name()='content']/@src")&.value
        order += 1 unless src && src == previous
        previous = src
        point["playOrder"] = order.to_s
      end
    end

    def fix_language
      return unless @language

      doc = parse(@layout.opf_path)
      return if doc.xpath(Diagnosis::LANGUAGE_XPATH).any? { _1.text.strip.present? }

      metadata = doc.at_xpath("//*[local-name()='metadata']") or return
      node = doc.at_xpath(Diagnosis::LANGUAGE_XPATH)
      unless node
        namespace = metadata.namespace_scopes.find { _1.href == DC } || metadata.add_namespace_definition("dc", DC)
        node = metadata.add_child(doc.create_element("language"))
        node.namespace = namespace
      end
      node.content = @language
      @texts[@layout.opf_path] = doc.to_xml(encoding: "UTF-8")
      fixed("missing_language", @layout.opf_path, "added dc:language #{@language}")
    end
  end
end
