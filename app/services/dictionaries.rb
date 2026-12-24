# The dictionaries readers look words up in: StarDict files the admin drops in storage/dictionaries, unpacked, one
# folder each. A first folder named after a language (storage/dictionaries/en/...) says which books they serve, and
# lets inflected words find their entry; without it a dictionary serves every book.
# The files come from outside: they are only read, never followed out of the folder, and every size is bounded.
module Dictionaries
  MAX_DICTIONARIES = 50

  # A dictionary SnugRead cannot use. The key is a translation of dictionaries.errors.
  class Unreadable < StandardError
    attr_reader :key

    def initialize(key)
      @key = key.to_s
      super(@key)
    end
  end

  def self.root = Rails.root.join("storage/dictionaries")

  def self.all
    root.glob("{*,*/*,*/*/*}.ifo").first(MAX_DICTIONARIES).filter_map { Dictionary.open(_1) }.sort_by { _1.name.downcase }
  end

  # The ones that can answer for a book now.
  def self.for(book) = all.select { _1.serves?(book.language) && _1.ready? }

  # Indexes the dictionaries that were never indexed, in the background. Safe to call from any page.
  def self.prepare
    waiting = all.select { _1.state == :waiting }
    return if waiting.empty?

    key = "dictionaries/prepare/#{Digest::SHA256.hexdigest(waiting.map(&:digest).sort.join)}"
    DictionaryIndexJob.perform_later if Rails.cache.write(key, true, unless_exist: true, expires_in: 10.minutes)
  end

  # Whether "Look up" has anywhere to look.
  def self.available_for?(book) = Setting.wiktionary_lookup? || self.for(book).any?

  # A word as it is compared: no case, no accents, no ligatures.
  def self.fold(word) = word.downcase(:fold).unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").gsub("œ", "oe").gsub("æ", "ae")
end
