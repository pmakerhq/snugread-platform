module Dictionaries
  # Definitions from Wiktionary, in the language of the reader: French words explained in English to an English reader.
  # Only used when an admin allowed it (Setting.wiktionary_lookup?): the word leaves the server, and nothing else does.
  class Wiktionary
    SOURCE = "wiktionary".freeze
    EDITIONS = %w[ en fr ].freeze
    MAX_SENSES = 8
    KEPT_FOR = 30.days

    def initialize(language, locale: I18n.locale)
      @language = language.to_s.downcase.split(/[-_]/).first
      @edition = EDITIONS.include?(locale.to_s) ? locale.to_s : EDITIONS.first
    end

    # Its titles know case: a word that starts a sentence is also asked without its capital.
    # [ headword, html ] of the first spelling with an entry in the language of the book, or nil. Answers are kept, "no
    # entry" included, so that a word is sent once. Raises Enrichment::TemporaryError when Wiktionary does not answer.
    def lookup(spellings)
      spellings.flat_map { [ _1, _1.downcase ] }.uniq.lazy.filter_map do |word|
        html = Rails.cache.fetch([ "wiktionary/v1", @edition, @language, word ], expires_in: KEPT_FOR) { definitions(word) || "" }
        [ word, html.html_safe ] if html.present?
      end.first
    end

    def page_url(word) = "https://#{@edition}.wiktionary.org/wiki/#{ERB::Util.url_encode(word)}"

    private

    def definitions(word)
      query = { action: "query", prop: "extracts", titles: word, redirects: 1, format: "json", formatversion: 2 }
      page = Enrichment::Http.json("https://#{@edition}.wiktionary.org/w/api.php?#{query.to_query}", provider: SOURCE)
      extract = page.is_a?(Hash) ? page.dig("query", "pages", 0, "extract") : nil
      senses(Nokogiri::HTML5.fragment(extract)) if extract.present?
    end

    # The numbered senses of each part of speech, without the quotations under them.
    def senses(page)
      kept = section(page).chunk_while { |_, node| !heading?(node) }.filter_map do |heading, *nodes|
        list = nodes.find { _1.name == "ol" } or next
        items = list.element_children.first(MAX_SENSES).each { |item| item.css("ul, ol, dl").each(&:remove) }.reject { _1.text.blank? }
        "<p><b>#{ERB::Util.html_escape(heading.text.strip)}</b></p><ol>#{items.map { "<li>#{_1.inner_html}</li>" }.join}</ol>" if items.any?
      end
      Article.sanitize(kept.join).presence
    end

    # What a page says about one language: from its title (h2) to the next one.
    def section(page)
      languages = page.element_children.slice_before { _1.name == "h2" }.select { _1.first.name == "h2" }
      found = languages.find { |title, *| name?(title.text) } if @language.present?
      found ||= languages.first if @language.blank?
      found.to_a.drop(1)
    end

    def heading?(node) = node.name.match?(/\Ah[3-6]\z/)

    # "Spanish; Castilian" is Spanish.
    def name?(title)
      names = I18nData.languages(@edition.upcase)[@language.upcase].to_s.downcase.split(/[;,]/).map(&:strip)
      names.include?(title.strip.downcase)
    end
  end
end
