module Enrichment
  # A title search is trusted only when the normalized title is identical and at least one
  # normalized author matches: no guessing.
  module Matcher
    module_function

    def match?(title:, author:, found_title:, found_authors:)
      return false if Enrichment.normalize(title).blank? || Enrichment.normalize(title) != Enrichment.normalize(found_title)

      wanted = Enrichment.normalize(author, sorted: true)
      wanted.present? && Array(found_authors).any? { Enrichment.normalize(_1, sorted: true) == wanted }
    end
  end
end
