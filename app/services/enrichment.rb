# Completes missing book metadata from public sources (Open Library, Google Books, BnF catalogue). Clients are
# pure: they return an Extractors::Result (or nil) and never touch the database; Enrichment::Run
# decides what is applied. The only network code lives in Enrichment::Http.
module Enrichment
  class Error < StandardError; end
  # HTTP 429; retry_after is the Retry-After header in seconds, when sent.
  class RateLimited < Error
    attr_reader :retry_after

    def initialize(message = "rate limited", retry_after: nil)
      super(message)
      @retry_after = retry_after
    end
  end
  # HTTP 5xx, timeouts and network failures: worth retrying later.
  class TemporaryError < Error; end
  # A URL outside the host allowlist: never fetched, never retried.
  class BlockedHost < Error; end
  # No provider could be asked (all cooling down or failing): worth a new lookup at retry_at.
  class Unavailable < Error
    attr_reader :retry_at

    def initialize(retry_at)
      super("every provider is cooling down")
      @retry_at = retry_at
    end
  end

  # A provider that answered 429 or failed is left alone this long (Retry-After wins for a 429).
  COOLDOWNS = { RateLimited => 15.minutes, TemporaryError => 5.minutes }.freeze

  # Minimum seconds between two outgoing requests to the same provider.
  mattr_accessor :min_interval, default: 1.0

  MARC_LANGUAGES = {
    "eng" => "en", "fre" => "fr", "fra" => "fr", "ger" => "de", "deu" => "de", "spa" => "es", "ita" => "it",
    "por" => "pt", "dut" => "nl", "nld" => "nl", "rus" => "ru", "lat" => "la", "gre" => "el", "ell" => "el",
    "chi" => "zh", "zho" => "zh", "jpn" => "ja", "ara" => "ar", "swe" => "sv", "dan" => "da", "nor" => "no",
    "fin" => "fi", "pol" => "pl", "cze" => "cs", "ces" => "cs", "hun" => "hu", "tur" => "tr", "heb" => "he",
    "kor" => "ko", "ukr" => "uk", "cat" => "ca"
  }.freeze

  module_function

  # Time until which a provider is skipped by every lookup, or nil. Kept in Rails.cache (Solid Cache):
  # one 429 stops all books from asking that provider again until it has cooled down.
  def cooling_until(source) = Rails.cache.read([ "enrichment/cooldown", source ])

  def cool_down(source, error)
    seconds = (error.retry_after if error.is_a?(RateLimited)) || COOLDOWNS.fetch(error.class)
    deadline = seconds.to_i.clamp(1, 1.day.to_i).seconds.from_now
    Rails.cache.write([ "enrichment/cooldown", source ], deadline, expires_at: deadline)
    deadline
  end

  # Automatic pass after each analysis: on unless SNUGREAD_AUTO_ENRICH=false.
  def auto? = ENV["SNUGREAD_AUTO_ENRICH"].to_s.downcase != "false"

  # "/languages/eng", "eng" (MARC) or "en" => "en"; unknown 3-letter codes are kept.
  def language(code)
    code = code.to_s.split("/").last.to_s.downcase
    MARC_LANGUAGES.fetch(code) { Extractors.language(code) }
  end

  # Free text to a date: "1813", "Jan 28, 1813" and "c1813" give the first day of the known period.
  def published_on(text)
    text = Extractors.clean(text)
    return unless text

    Extractors.date(text) || begin
      exact = Date.parse(text) if text.match?(/\d{4}/) && text.match?(/[A-Za-z]{3}/) && text.match?(/\d{1,2}/)
      exact || (year = text[/(?<!\d)(\d{4})(?!\d)/, 1]) && Extractors.date(year)
    rescue Date::Error
      (year = text[/(?<!\d)(\d{4})(?!\d)/, 1]) && Extractors.date(year)
    end
  end

  # Lower-case ASCII words, so "Austen, Jane" and "jane AUSTEN" compare equal as author names
  # and "Pride & Prejudice" matches "Pride and Prejudice".
  def normalize(text, sorted: false)
    words = I18n.transliterate(text.to_s.downcase).gsub("&", " and ").gsub(/[^a-z0-9]+/, " ").split
    (sorted ? words.sort : words).join(" ")
  end
end
