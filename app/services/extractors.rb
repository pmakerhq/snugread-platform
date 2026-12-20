# Metadata extractors, one per book format. Contract: `Extractors.for(format).call(absolute_path)`
# returns an Extractors::Result or raises Extractors::UnreadableFile. Extractors are pure: they
# never touch the database and never write next to the book file. Persisting a Result is
# Book#assign_metadata's job.
module Extractors
  Result = Data.define(:title, :authors, :series, :series_position, :language, :publisher,
                       :published_on, :isbn, :description, :subjects, :page_count, :cover) do
    # authors: [{ name:, sort_name:, role: }] in file order; cover: { io:, filename:, content_type: } or nil.
    def initialize(title: nil, authors: [], series: nil, series_position: nil, language: nil, publisher: nil,
                   published_on: nil, isbn: nil, description: nil, subjects: [], page_count: nil, cover: nil)
      super
    end
  end

  module_function

  # The extractor class for a format ("epub"), or nil when the format has none yet.
  def for(format)
    "Extractors::#{format.to_s.camelize}".safe_constantize
  end

  # Stripped single-line string, blank => nil.
  def clean(text) = text.to_s.scrub.squish.presence

  # "en-US" => "en"; anything that is not a 2-3 letter primary tag => nil.
  def language(text)
    tag = clean(text)&.downcase&.split(/[-_]/)&.first
    tag if tag&.match?(/\A[a-z]{2,3}\z/)
  end

  # "1813", "1813-01", "1813-01-28T00:00:00+00:00" => Date (first day of the period); placeholders and junk => nil.
  def date(text)
    year, month, day = clean(text)&.match(/\A(\d{4})(?:-(\d{2})(?:-(\d{2}))?)?(?!\d)/)&.captures&.map { _1&.to_i }
    return if year.nil? || year <= 101 # 0101-01-01 is the "unknown" placeholder of desktop tools

    Date.new(year, month || 1, day || 1)
  rescue Date::Error
    nil
  end

  BLOCK_TAGS = "p,div,li,h1,h2,h3,h4,h5,h6,blockquote,tr".freeze

  # HTML to plain text, paragraphs kept as newlines. Never returns markup. The document <title> is not body text.
  def plain_text(html)
    fragment = Nokogiri::HTML5.fragment(html.to_s.scrub)
    fragment.css("script,style,title").remove
    fragment.css("br").each { _1.replace("\n") }
    fragment.css(BLOCK_TAGS).each { _1.add_next_sibling("\n") }
    fragment.text.gsub(/[ \t]+/, " ").gsub(/ *\n[ \n]*/, "\n").strip.presence
  end
end
