module Books
  # Text of an EPUB document before the start of a CFI written by the web reader, for example
  # epubcfi(/6/14!/4/2/18,/1:35,/3:52): after the "!", even steps count elements, odd steps the text between
  # them, and ":35" UTF-16 units inside that text. nil whenever the place cannot be found for sure.
  # No maintained Ruby library resolves CFIs; this reads only the subset foliate-js writes.
  module EpubCfi
    # Private-use character, absent from real text, that marks the place while the markup becomes plain text.
    MARK = "\u{F0000}".freeze
    TABLE_PARTS = %w[ thead tbody tfoot tr td th ].freeze
    XML_ENTITIES = %w[ amp lt gt quot apos ].freeze

    module_function

    def text_before(xhtml, cfi)
      steps, offset = start_of(cfi)
      return if xhtml.nil? || steps.blank?

      doc = parse(xhtml) or return
      return unless mark(doc.root, steps, offset)

      text, found = Extractors.plain_text(doc.root.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)).to_s.split(MARK, 2)
      text.strip if found
    end

    # [ [ 4, 2, 18, 1 ], 35 ]: the steps inside the document and the offset in the last one.
    def start_of(cfi)
      parent, start = cfi.to_s[/\Aepubcfi\((.*)\)\z/m, 1].to_s.gsub(/\[(?:\^.|[^\]^])*\]/m, "").split(",")
      local = "#{parent}#{start}".split("!", 2)[1].to_s
      return unless local.match?(%r{\A(/\d+)+(:\d+)?\z})

      [ local.scan(%r{/(\d+)}).flatten.map(&:to_i), local[/:(\d+)/, 1].to_i ]
    end

    # The reader falls back to an HTML parser, and other steps, on a document that is not well formed.
    def parse(xhtml)
      source = xhtml.dup.force_encoding(Encoding::UTF_8).scrub.gsub(/&([a-zA-Z]\w*);/) do |entity|
        code = Nokogiri::HTML4::NamedCharacters[$1] unless XML_ENTITIES.include?($1)
        code ? "&##{code};" : entity
      end
      doc = Nokogiri::XML(source, nil, "UTF-8", TextExtractor::XML_OPTIONS)
      doc if doc.errors.none?(&:error?) && doc.errors.none?(&:fatal?) && doc.root
    end

    def mark(node, steps, offset)
      *path, last = steps
      path.each { node = node && element(node, _1) }
      return unless node

      if last.even?
        mark_element(element(node, last))
      else
        mark_text(node, last / 2, offset)
      end
    end

    # Text between the rows or cells of a table is moved in front of the table when read as HTML: there, the mark
    # goes at the start of the first cell.
    def mark_element(element)
      return unless element

      mark = Nokogiri::XML::Text.new(MARK, element.document)
      cell = element.at_xpath("descendant-or-self::*[local-name()='td' or local-name()='th']") if TABLE_PARTS.include?(element.name)
      cell ? cell.prepend_child(mark) : element.add_previous_sibling(mark)
    end

    def element(node, step) = (node.element_children[(step / 2) - 1] if step.even? && step.positive?)

    # The text before element number `index` (0 based), often split by comments or CDATA.
    def mark_text(node, index, offset)
      elements = 0
      node.children.each do |child|
        elements += 1 if child.element?
        next unless elements == index && (child.text? || child.cdata?)

        units = child.content.encode(Encoding::UTF_16LE)
        if offset <= units.bytesize / 2
          before, after = [ units.byteslice(0, offset * 2), units.byteslice(offset * 2..) ].map { _1.encode(Encoding::UTF_8, invalid: :replace, replace: "") }
          return child.replace(Nokogiri::XML::Text.new("#{before}#{MARK}#{after}", node.document))
        end
        offset -= units.bytesize / 2
      end
      nil
    end
  end
end
