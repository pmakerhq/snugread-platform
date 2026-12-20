module Enrichment
  # Catalogue of the Bibliothèque nationale de France (French legal deposit), SRU API, keyless:
  # https://api.bnf.fr/fr/api-sru-catalogue-general. Strong on French books and bandes dessinées,
  # which the other providers often lack. Dublin Core records; no covers.
  class Bnf
    ENDPOINT = "https://catalogue.bnf.fr/api/SRU".freeze
    SOURCE = "bnf".freeze
    # Creators kept as authors: writers and artists; colorists, translators, prefacers... are not.
    AUTHOR_ROLES = /auteur|autrice|scénar|scenar|dessin|illustr/i

    # Extractors::Result of the first record carrying the ISBN, or nil.
    def lookup(isbn:, cover: true)
      isbn13 = Extractors::Isbn.normalize(isbn) or return
      record = records(%(bib.isbn all "#{isbn13}")).find { isbns(_1).include?(isbn13) } or return
      from_record(record, dated: true)
    end

    # Records whose main title is the title and that are by the author or, without an author, part of
    # the series (the title index holds the series). Nil when none match or the matches disagree on
    # authors: a comic title alone is not enough to guess.
    def search(title:, author: nil, series: nil, cover: true)
      return unless author || series

      scope = author ? %(bib.author all "#{quote(author)}") : %(bib.title all "#{quote(series)}")
      found = records(%(bib.title all "#{quote(title)}" and #{scope})).select do |record|
        Enrichment.normalize(main_title(record)) == Enrichment.normalize(title) &&
          (author.nil? || Matcher.match?(title:, author:, found_title: main_title(record), found_authors: names(record)))
      end
      return if found.empty? || found.map { |record| names(record).map { Enrichment.normalize(_1, sorted: true) }.sort }.uniq.size > 1

      # Several editions: their dates differ, so none is taken.
      from_record(found.first, dated: found.one?, isbn: found.one?)
    end

    private
      def records(query)
        params = { version: "1.2", operation: "searchRetrieve", query:, recordSchema: "dublincore", maximumRecords: 10 }
        body = Http.text("#{ENDPOINT}?#{URI.encode_www_form(params)}", provider: SOURCE) or return []
        Nokogiri::XML(body).remove_namespaces!.xpath("//recordData/dc")
      end

      def quote(text) = text.to_s.delete('"\\')

      def field(record, name) = Extractors.clean(record.at_xpath(name)&.text)

      # "Les trois baudets / Emmanuel Guibert, Marc Boutavant" => "Les trois baudets"
      def main_title(record) = field(record, "title").to_s.split(" / ").first.to_s.strip

      # "Guibert, Emmanuel (1964-....). Auteur du texte" => "Emmanuel Guibert"
      def names(record)
        record.xpath("creator").filter_map do |node|
          text = Extractors.clean(node.text) or next
          role = text[/\.\s+([^.()]+)\z/, 1]
          next if role && !role.match?(AUTHOR_ROLES)

          SortName.display_person(text.sub(/\s*\(.*\z/, "").sub(/\.\s+[^.()]+\z/, ""))
        end
      end

      def isbns(record)
        record.xpath("identifier").filter_map { _1.text[/\AISBN\s+(.+)\z/, 1] }.filter_map { Extractors::Isbn.normalize(_1) }
      end

      def from_record(record, dated:, isbn: true)
        Extractors::Result.new(
          title: Extractors.clean(main_title(record)),
          authors: names(record).map { { name: _1, sort_name: SortName.person(_1), role: "author" } },
          # "BD kids (Montrouge)" => "BD kids"
          publisher: Extractors.clean(field(record, "publisher").to_s.sub(/\s*\([^)]*\)\z/, "")),
          published_on: (Enrichment.published_on(field(record, "date")) if dated),
          language: Enrichment.language(field(record, "language")),
          isbn: (isbns(record).first if isbn)
        )
      end
  end
end
