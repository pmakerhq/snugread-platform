module Epub
  # The link elements of a table-of-contents document.
  module Toc
    NAV_XPATH = "//*[local-name()='nav'][@*[local-name()='type'][contains(concat(' ', normalize-space(.), ' '), ' toc ')]]//*[local-name()='a']".freeze
    NCX_XPATH = "//*[local-name()='navPoint']/*[local-name()='content']".freeze

    module_function

    # [[element, attribute name], ...] in document order.
    def each_link(doc, kind)
      kind == :ncx ? doc.xpath(NCX_XPATH).map { [ _1, "src" ] } : doc.xpath(NAV_XPATH).map { [ _1, "href" ] }
    end
  end
end
