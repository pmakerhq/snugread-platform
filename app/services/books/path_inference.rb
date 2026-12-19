# Infers series, position and title from a path relative to the library root. Pure: a string in, an
# Extractors::Result out (only series, series_position and title set), no filesystem access.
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
    FOLDER_NUMBER = /\A(?<pos>#{NUM})(?:\s+-\s+(?<title>.+))?\z/

    module_function

    def call(relative_path)
      *folders, file = relative_path.to_s.unicode_normalize(:nfkc).split("/").reject(&:empty?)
      stem = clean(file.to_s.sub(/\.[A-Za-z0-9]{1,5}\z/, ""))
      parent = clean(folders.last.to_s)

      # Author/Title (Year)/Title - Author.epub: the folder carries the title, the author part is ignored.
      return result(title: parent) if parent.present? && stem.downcase.start_with?("#{parent.downcase} - ")

      if (m = RANGE.match(stem))
        result(series: tidy(m[:series]), title: stem)
      elsif (m = VOLUME.match(stem) || HASH.match(stem) || NUMBERED_TITLE.match(stem))
        result(series: tidy(m[:series]), position: m[:pos], title: m[:title] || stem)
      elsif parent.present? && (m = FOLDER_NUMBER.match(stem)) && position?(m[:pos], m[:title])
        result(series: parent, position: m[:pos], title: m[:title] || stem)
      else
        result(title: stem)
      end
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

    def result(title: nil, series: nil, position: nil)
      Extractors::Result.new(title: title.presence, series:, series_position: position && BigDecimal(position))
    end
  end
end
