module Dictionaries
  # What the dictionaries of the server say about a word of a book, then Wiktionary when they say nothing and an admin
  # allowed it.
  class Lookup
    # source: the name of the dictionary. url: the page on Wiktionary, for its answers only.
    Definition = Data.define(:headword, :html, :source, :url)

    MAX_LENGTH = 100

    attr_reader :word

    def initialize(word, book:)
      @word = word.to_s.scrub("").unicode_normalize(:nfc).delete("\u00AD\u200B\u2060").tr("’ʼ", "'").squish.gsub(/\A[^\p{L}\p{N}]+|[^\p{L}\p{M}\p{N}]+\z/, "")
      @book = book
    end

    def valid? = word.present? && word.length <= MAX_LENGTH

    def definitions = @definitions ||= local.presence || online

    # Wiktionary was asked and did not answer: "no entry" would be wrong.
    def unavailable? = definitions && @unavailable.present?

    private

    # A selection rarely stops at the dictionary form: "l'homme" is "homme", "Emma's" is "Emma".
    def spellings = [ word, word.sub(/'s\z/i, ""), word[/\A\p{L}{1,7}'(\p{L}{2,})\z/, 1] ].compact.uniq

    def local
      Dictionaries.for(@book).flat_map do |dictionary|
        dictionary.lookup(spellings).map { |headword, html| Definition.new(headword:, html:, source: dictionary.name, url: nil) }
      rescue Unreadable, SystemCallError, SQLite3::Exception => e
        Rails.logger.error("Dictionary #{dictionary.name} could not be read: #{e.class}: #{e.message}")
        []
      end
    end

    def online
      return [] unless Setting.wiktionary_lookup?

      wiktionary = Wiktionary.new(@book.language)
      headword, html = wiktionary.lookup(spellings)
      html ? [ Definition.new(headword:, html:, source: "Wiktionary", url: wiktionary.page_url(headword)) ] : []
    rescue Enrichment::TemporaryError, Enrichment::RateLimited => e
      Rails.logger.warn("Wiktionary did not answer: #{e.message}")
      @unavailable = true
      []
    end
  end
end
