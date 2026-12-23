module Koreader
  # Places in an opened EPUB, as CREngine names them (`/body/DocFragment[3]/body/div/p[12]/text().40`: the
  # 3rd document of the spine, then elements counted per name) and as the web reader does (a CFI, and the
  # fraction of the section and of the book).
  class EpubPlaces
    XPOINTER = %r{\A/body/DocFragment(?:\[(\d{1,9})\])?(/.*)?\z}
    STEP = %r{\A([^\[\].()]+)(?:\[(\d{1,9})\])?(?:\.\d+)?\z}
    TEXT_STEP = %r{\Atext\(\)(?:\[(\d{1,9})\])?(?:\.(\d{1,9}))?\z}
    # libxml2 codes for an entity the document does not declare (&nbsp;): the tree is right without it.
    UNDECLARED_ENTITY = [ 26, 27 ].freeze

    Section = Data.define(:item, :path, :size)

    def self.open(path) = Epub::Package.open(path) { |package| yield new(package) }

    def initialize(package)
      @package = package
      @layout = Epub::Layout.new(package)
    end

    # The href and locations of a locator, nil when the XPointer does not belong to this book.
    def locations(xpointer)
      match = XPOINTER.match(xpointer) or return
      number, steps = match.captures
      section = sections[(number || 1).to_i - 1] if number != "0"
      return unless section&.path

      root, = parse(section)
      node, offset = resolve_xpath(root, steps.to_s.split("/").compact_blank) if root
      progression = node ? progression_of(root, node, offset) : 0.0
      { "href" => section.path,
        "locations" => { "progression" => progression, "totalProgression" => total_progression(section, progression),
                         "cfi" => ("epubcfi(#{element_steps(section.item)}!#{cfi_steps(node, offset)})" if node) }.compact }
    end

    # The XPointer of a locator, nil when there is nothing to open. Never more precise than what CREngine is
    # sure to find: it goes to the first page for a pointer it cannot resolve.
    def xpointer(locator, percentage)
      locations = locator["locations"].is_a?(Hash) ? locator["locations"] : {}
      section = section_of(locator)
      progression = locations["progression"]
      section, progression = section_at(locations["totalProgression"] || percentage) unless section && progression.is_a?(Numeric)
      return unless section

      fragment = "/body/DocFragment[#{sections.index(section) + 1}]"
      root, well_formed = parse(section)
      # Each engine repairs a document that is not well-formed in its own way: only its start is certain.
      return fragment unless well_formed

      node, offset = resolve_cfi(root, locations["cfi"]) || node_at(root, progression)
      fragment + xpath(root, node, offset)
    end

    private
      # One per spine item CREngine makes a DocFragment of: every one whose manifest item exists.
      def sections
        @sections ||= begin
          items = @layout.items.index_by { it[:id] }
          package_document.xpath("//*[local-name()='spine']/*[local-name()='itemref']").filter_map do |ref|
            item = items[ref["idref"]] or next
            Section.new(item: ref, path: item[:path], size: item[:path] && ref["linear"] != "no" ? @package.size(item[:path]) : 0)
          end
        end
      end

      def package_document = @package_document ||= @layout.parse(@package.read(@layout.opf_path))

      # [ root element, well-formed? ]. As in the web reader, a document that is not XML is read as HTML.
      def parse(section)
        return unless section.path

        bytes = @package.read(section.path)
        document = @layout.parse(bytes)
        return [ document.root, true ] if document.root && document.errors.all? { UNDECLARED_ENTITY.include?(it.code) }

        [ Nokogiri::HTML5(Epub::Text.to_utf8(bytes).first, max_tree_depth: -1).root, false ]
      end

      # --- book-wide measure: the size of the sections, as in the web reader
      def total_size = sections.sum(&:size)

      def total_progression(section, progression)
        return 0.0 if total_size.zero?

        (sections.take(sections.index(section)).sum(&:size) + progression * section.size) / total_size
      end

      def section_at(fraction)
        rest = fraction.to_f.clamp(0, 1) * total_size
        linear = sections.select { it.size.positive? }
        linear.each do |section|
          return [ section, rest / section.size ] if rest < section.size || section.equal?(linear.last)

          rest -= section.size
        end
        nil
      end

      def section_of(locator)
        href = locator["href"].to_s.sub(/#.*\z/m, "").delete_prefix("/")
        paths = [ href, URI::DEFAULT_PARSER.unescape(href) ]
        sections.find { it.path && paths.include?(it.path) }
      end

      # --- text measure of a section
      def texts(root) = (root.element_children.find { it.name.casecmp?("body") } || root).xpath(".//text()")

      def progression_of(root, node, offset)
        start = node.text? ? node : node.at_xpath("(.//text() | following::text())[1]")
        lengths = texts(root).map { [ it == start, it.text.length ] }
        total = lengths.sum(&:last)
        return 0.0 if total.zero?

        before = lengths.take_while { |found, _| !found }.sum(&:last)
        (before + offset.to_i).fdiv(total).clamp(0.0, 1.0)
      end

      def node_at(root, progression)
        nodes = texts(root).to_a
        rest = (nodes.sum { it.text.length } * progression.clamp(0, 1)).floor
        node = nodes.find { (rest -= it.text.length).negative? }
        return [ node, rest + node.text.length ] if node && !node.blank?

        [ nodes.drop(nodes.index(node) || nodes.size).find { !it.blank? } || nodes.reverse_each.find { !it.blank? }, 0 ]
      end

      # --- CREngine
      # Follows the steps as far as they lead: the nearest parent is still the right page, or close to it.
      def resolve_xpath(root, steps)
        node = root
        steps.each do |step|
          if (match = TEXT_STEP.match(step))
            text = node.xpath("./text()")[[ match[1].to_i - 1, 0 ].max]
            return text ? [ text, text.text.scan(/\s+|\S/).first(match[2].to_i).sum(&:length) ] : [ node, nil ]
          end

          _, name, index = STEP.match(step).to_a
          child = node.element_children.select { it.name.casecmp?(name.to_s) }[[ index.to_i - 1, 0 ].max]
          return [ node, nil ] unless child

          node = child
        end
        [ node, nil ] unless node == root
      end

      def xpath(root, node, offset)
        return "" unless node
        return element_path(root, node).to_s if node.element?

        parent = element_path(root, node.parent)
        return parent + text_step(node, offset) if parent && countable?(node)

        element_path(root, node.previous_element || node.parent).to_s
      end

      def element_path(root, element)
        chain = [ element, *element.ancestors.take_while { it.element? && it != root } ].reverse
        chain.shift while chain.any? && !chain.first.name.casecmp?("body")
        # A prefixed element (svg:g) has no name both sides agree on: stop at its parent.
        chain = chain.take_while { it.namespace&.prefix.nil? }
        chain.map { |node| "/#{node.name.downcase}#{position_among_siblings(node)}" }.join.presence
      end

      def position_among_siblings(node)
        same = node.parent.element_children.select { it.name.casecmp?(node.name) }
        "[#{same.index(node) + 1}]" if same.many?
      end

      # CREngine drops some of the blank text nodes, depending on the styles around them: after one of those,
      # or after an entity only one side expands, the rank of a text is not certain.
      def countable?(text)
        before = text.parent.children.take_while { it != text }
        [ *before, text ].all? { it.element? || it.comment? || (it.text? && !it.blank?) }
      end

      # It also collapses white space, so offsets count collapsed characters: never past the end.
      def text_step(node, offset)
        "/text()[#{node.parent.xpath("./text()").index(node) + 1}].#{node.text[0, offset.to_i].gsub(/\s+/, " ").length}"
      end

      # --- EPUB CFI: even steps are elements, odd ones the text between them
      def element_steps(element)
        parents = [ element, *element.ancestors.select(&:element?) ][0..-2]
        parents.reverse.map { |node| "/#{(node.parent.element_children.index(node) + 1) * 2}" }.join
      end

      def cfi_steps(node, offset)
        return element_steps(node) if node.element?

        earlier = node.parent.children.take_while { it != node }
        elements = earlier.count(&:element?)
        texts = earlier.reverse.take_while { !it.element? }.select(&:text?)
        "#{element_steps(node.parent)}/#{elements * 2 + 1}:#{utf16_length(texts.sum("", &:text)) + utf16_length(node.text[0, offset.to_i])}"
      end

      # [ node, offset ] of the start of a CFI, nil when it does not resolve in this document.
      def resolve_cfi(root, cfi)
        inner = cfi.to_s[/\Aepubcfi\((.*)\)\z/m, 1] or return
        parent, start = inner.gsub(/\[(?:\^.|[^\]^])*\]/m, "").split(",") # assertions are not needed
        *, steps = "#{parent}#{start}".split("!", -1)
        return unless steps.to_s.match?(%r{\A(?:/\d{1,9})+(?::\d{1,9})?\z})

        node = root
        steps.scan(%r{/(\d+)}).flatten.map(&:to_i).each do |step|
          return text_in(node, step / 2, steps[/:(\d+)/, 1].to_i) || [ node, nil ] if step.odd?

          child = node.element_children[step / 2 - 1] if step.positive?
          break unless child

          node = child
        end
        [ node, nil ] unless node == root
      end

      # The text node, and the offset in it, of a place in the text that follows `elements` elements.
      def text_in(element, elements, offset)
        first = elements.zero? ? 0 : element.children.index(element.element_children[elements - 1] || (return)) + 1
        texts = element.children[first..].take_while { !it.element? }.select(&:text?)
        texts.each do |text|
          length = utf16_length(text.text)
          return [ text, characters(text.text, offset) ] if offset <= length

          offset -= length
        end
        texts.last && [ texts.last, texts.last.text.length ]
      end

      # CFI offsets count UTF-16 units, CREngine and Ruby count characters.
      def utf16_length(text) = text.encode("UTF-16LE").bytesize / 2
      def characters(text, units) = text.encode("UTF-16LE").byteslice(0, units * 2).encode("UTF-8", invalid: :replace, replace: "").length
  end
end
