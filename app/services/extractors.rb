# Metadata extractors, one per book format. Contract: `Extractors.for(format).call(absolute_path)`
# returns an Extractors::Result or raises Extractors::UnreadableFile. Extractors are pure: they
# never touch the database and never write next to the book file. Persisting a Result is
# Book#assign_metadata's job.
module Extractors
  Result = Data.define(:title, :authors, :series, :series_position, :language, :publisher,
                       :published_on, :isbn, :description, :subjects, :page_count, :cover, :warning, :software) do
    # authors: [{ name:, sort_name:, role: }] in file order; cover: { io:, filename:, content_type: } or nil.
    # warning: an extractors.errors key when the file was read despite a defect (a repair may help).
    # software: names of the tools that wrote the file (PDF Creator/Producer), never an author or title.
    def initialize(title: nil, authors: [], series: nil, series_position: nil, language: nil, publisher: nil,
                   published_on: nil, isbn: nil, description: nil, subjects: [], page_count: nil, cover: nil, warning: nil, software: [])
      super
    end

    # Drops the title and authors that are tool names or placeholders (see Extractors.junk_author?).
    def without_junk(filename:)
      with(title: (title unless Extractors.junk_title?(title, software:, filename:)),
           authors: authors.reject { Extractors.junk_author?(_1[:name], software:, filename:) })
    end
  end

  # Values tools write where the author or title belongs. ponytail: a curated list; add a tool
  # here when one shows up in real files.
  SOFTWARE = Regexp.union(
    /\b(calibre|acrobat|adobe (pdf|indesign|photoshop|illustrator|distiller)|ilovepdf|pdfium|ghostscript|pdf-?tex|converter)\b/i,
    /\b(quartz pdfcontext|libre ?office|open ?office|microsoft.? (word|office|excel|powerpoint))\b/i,
    /pdf.*(creator|generator|printer|writer|maker)|(creator|generator).*pdf/i
  )
  PLACEHOLDER = %r{\A[\s\p{P}]*(unknown|anonymous|anonyme|inconnu|administrat(or|eur)|admin|user|owner|untitled|sans titre|null|none|n/a)[\s\p{P}]*\z}i
  DOCUMENT_NAME = /\AMicrosoft (Word|Excel|PowerPoint) - |\.(docx?|indd|pdf|tex|epub|mobi|azw3?|cbz|cbr|rtf|odt)\z/i

  module_function

  # The extractor class for a format ("epub"), or nil when the format has none yet.
  def for(format)
    "Extractors::#{format.to_s.camelize}".safe_constantize
  end

  # A title that names no book: a placeholder, a document file name (the book's own included) or
  # the tool that wrote the file. A title equal to the file name without extension is kept: it
  # is often the better cased one.
  def junk_title?(title, software: [], filename: nil)
    value = clean(title) or return false
    value.match?(PLACEHOLDER) || value.match?(DOCUMENT_NAME) || same_as?(value, software, nil) ||
      value.casecmp?(File.basename(filename.to_s))
  end

  # An author that is no person: a placeholder, software ("CBZ and CBR to PDF Converter"), the tool
  # that wrote the file, or the file name.
  def junk_author?(name, software: [], filename: nil)
    value = clean(name) or return false
    value.match?(PLACEHOLDER) || value.match?(SOFTWARE) || value.match?(DOCUMENT_NAME) || same_as?(value, software, filename)
  end

  def same_as?(value, software, filename)
    base = File.basename(filename.to_s)
    candidates = Array(software) + ([ base, File.basename(base, ".*") ] if filename.present?).to_a
    candidates.any? { (other = clean(_1)) && other.casecmp?(value) }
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

  # The text without its spaces, soft hyphens included: the measure that the server and the pages of the reader share.
  def letters(text) = text.gsub(/[[:space:]\u00AD]+/, "")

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
