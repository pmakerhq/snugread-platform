# Infers series, position, title and, when unambiguous, the author from a path relative to the
# library root. Pure: a string in, an Extractors::Result out, no filesystem or database access; the
# caller passes what the library already knows through known_series / known_author.
# Embedded metadata always wins: callers record the result with source "path", the lowest rank.
module Books
  module PathInference
    NUM = /\d+(?:\.\d+)?/
    # "vol 2", "Volume 2", "v02", "tome 2", "T02"
    MARK = /(?:(?:vol(?:ume)?|tome)\.?\s*|[vt])/i
    RANGE = /\A(?<series>.+?)\s+(?:#{MARK}|\#\s*)?#{NUM}\s*-\s*(?:#{MARK}|\#\s*)?#{NUM}\z/i
    NUMBERED_TITLE = /\A(?<series>.+?)(?:\s+-)?\s+(?<pos>#{NUM})\s+-\s+(?<title>.+)\z/
    HASH = /\A(?<series>.+?)\s*\#\s*(?<pos>#{NUM})(?:\s*-\s*(?<title>.+))?\z/
    VOLUME = /\A(?<series>.+?)(?:\s+-)?\s+#{MARK}(?<pos>#{NUM})(?:\s+-\s+(?<title>.+))?\z/i
    DASHED_NUMBER = /\A(?<series>.+?)\s+-\s+(?<pos>#{NUM})\z/
    FOLDER_NUMBER = /\A(?<pos>#{NUM})(?:\s+-\s+(?<title>.+))?\z/
    # What BookLayout writes for a book without author: "Title - Unknown Author.epub".
    UNKNOWN_AUTHOR = / - #{Regexp.escape(BookLayout::UNKNOWN_AUTHOR)}\z/i
    NOTHING = ->(_name) { false }

    module_function

    # comic: prefer "Series - Title" for an ambiguous "A - B" (comic formats, image-only PDFs).
    def call(relative_path, comic: false, known_series: NOTHING, known_author: NOTHING)
      *folders, file = relative_path.to_s.unicode_normalize(:nfkc).split("/").reject(&:empty?)
      stem = clean(file.to_s.sub(/\.[A-Za-z0-9]{1,5}\z/, ""))
      folders = folders.map { clean(_1) }
      parent = folders.last.to_s
      author = nil

      # Author/Title (Year)/Title - Author.epub: the folder carries the title, the file name the author.
      if parent.present? && folders[-2].present? && stem.casecmp?("#{parent} - #{folders[-2]}")
        author = folders[-2]
        stem = parent
        parent = ""
      elsif parent.present? && stem.casecmp?("#{parent} - #{BookLayout::UNKNOWN_AUTHOR}")
        stem = parent
        parent = ""
      end
      stem = stem.sub(UNKNOWN_AUTHOR, "")

      found = if (m = RANGE.match(stem))
        result(series: tidy(m[:series]), title: stem)
      elsif (m = VOLUME.match(stem) || HASH.match(stem) || NUMBERED_TITLE.match(stem))
        folder_author(result(series: tidy(m[:series]), position: m[:pos], title: m[:title] || stem), folders, known_author)
      elsif (m = DASHED_NUMBER.match(stem)) && position?(m[:pos], nil)
        result(series: tidy(m[:series]), position: m[:pos], title: stem)
      elsif parent.present? && (m = FOLDER_NUMBER.match(stem)) && position?(m[:pos], m[:title])
        folder_author(result(series: parent, position: m[:pos], title: m[:title] || stem), folders, known_author)
      else
        dashed(stem, parent, comic, known_series, known_author) || result(title: stem)
      end
      author && found.authors.empty? ? found.with(authors: result(author:).authors) : found
    end

    # "A - B": the series or author the library (or the parent folder) already knows wins; a comic
    # falls back to Series - Title; anything else stays a plain title.
    def dashed(stem, parent, comic, known_series, known_author)
      left, right = stem.split(/\s+-\s+/, 2)
      return if right.blank? || !left.match?(/\p{L}/)

      if parent.casecmp?(left) || known_series.(left) then result(series: left, title: right)
      elsif known_author.(left) then result(title: right, author: left)
      elsif known_author.(right) then result(title: left, author: right)
      elsif comic then result(series: left, title: right)
      end
    end

    # Author/Series/03 - Title: the top folder is the author only when the library knows that name.
    def folder_author(found, folders, known_author)
      name = folders[-2]
      return found unless found.authors.empty? && name.present? && found.series&.casecmp?(folders[-1]) && known_author.(name)

      found.with(authors: [ author_entry(name) ])
    end

    # Drops bracketed release tags anywhere, turns "_" and word-separating "." into spaces.
    def clean(text)
      text.gsub(/\[[^\]]*\]|\([^)]*\)/, " ").tr("_", " ").gsub(/(?<!\d)\.(?!\s)|\.(?!\d)(?!\s)/, " ").squish
    end

    def tidy(series) = series.sub(/[\s\-,:]+\z/, "").presence

    # A bare year (1800-2100) only counts when followed by " - ".
    def position?(number, title)
      title.present? || !number.match?(/\A(?:18|19|20)\d\d\z|\A2100\z/)
    end

    def author_entry(name) = { name:, sort_name: nil, role: "author" }

    def result(title: nil, series: nil, position: nil, author: nil)
      author = nil if author&.casecmp?(BookLayout::UNKNOWN_AUTHOR)
      Extractors::Result.new(title: title.presence, series:, series_position: position && BigDecimal(position),
                             authors: author.present? ? [ author_entry(author) ] : [])
    end
  end
end
