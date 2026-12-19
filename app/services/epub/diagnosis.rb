module Epub
  # Lists what is wrong with an EPUB, read-only. Codes: encoding_declaration, broken_toc_link,
  # missing_language. Epub::Repair fixes what can be fixed without guessing.
  class Diagnosis
    LANGUAGE_XPATH = "//*[local-name()='metadata']/*[local-name()='language']".freeze

    def self.call(path) = new(path).call

    def initialize(path)
      @path = path
    end

    def call
      Package.open(@path) do |package|
        layout = Layout.new(package)
        [ *encoding_issues(layout), *toc_issues(layout), *language_issues(layout) ]
      end
    end

    private

    def encoding_issues(layout)
      layout.xml_entries.filter_map do |name|
        detail = Text.problem(layout.package.read(name))
        Issue.new("encoding_declaration", name, detail) if detail
      end
    end

    def toc_issues(layout)
      links = TocLinks.new(layout)
      layout.toc_documents.flat_map do |toc|
        Epub::Toc.each_link(layout.parse(layout.package.read(toc.path)), toc.kind).filter_map do |node, attribute|
          check = links.check(node[attribute], from: toc.path)
          detail = case check.status
          when :fixable then "#{node[attribute]}: spelled differently, matches #{check.target}"
          when :bad_fragment then "#{node[attribute]}: no such anchor in #{check.target}"
          when :missing then "#{node[attribute]}: no such file"
          end
          Issue.new("broken_toc_link", toc.path, detail) if detail
        end
      end
    end

    def language_issues(layout)
      languages = layout.parse(layout.package.read(layout.opf_path)).xpath(LANGUAGE_XPATH)
      languages.any? { _1.text.strip.present? } ? [] : [ Issue.new("missing_language", layout.opf_path, "no dc:language") ]
    end
  end
end
