# Pure path builder for files in writable libraries:
#   series:      Author/Series/Series 01 - Title.epub
#   comic:       Series/Series #001 - Title.cbz
#   standalone:  Author/Title (Year)/Title - Author.epub
# No gem: zaru only strips characters, it does not cover reserved names, NFC or byte truncation.
module BookLayout
  COMIC_FORMATS = %w[ cbz cbr ].freeze
  RESERVED_NAMES = (%w[ CON PRN AUX NUL ] + (1..9).flat_map { |n| [ "COM#{n}", "LPT#{n}" ] }).freeze
  MAX_BYTES = 200
  UNKNOWN_AUTHOR = "Unknown Author".freeze
  EXTENSION = /\.[A-Za-z0-9]{1,5}\z/

  module_function

  # Whether a file at `current` is where `wanted` puts it: the same path, or the wanted path with the
  # collision suffix BookOrganizeJob adds when the place was taken (" (2)").
  def at?(current, wanted)
    ext = File.extname(wanted)
    current == wanted || current.match?(/\A#{Regexp.escape(wanted.delete_suffix(ext))} \(\d+\)#{Regexp.escape(ext)}\z/)
  end

  # comic: lays out an image-only PDF like a CBZ.
  def relative_path(format:, title:, author: nil, series: nil, series_position: nil, year: nil, comic: false)
    ext = format.to_s.downcase
    title = title.presence || "Unknown"
    author = author.presence || UNKNOWN_AUTHOR
    series = series.presence

    if series && (comic || COMIC_FORMATS.include?(ext))
      comic_path(series, series_position, title, ext)
    elsif series
      File.join(sanitize(author), sanitize(series), sanitize("#{series_label(series, series_position, title, pad: 2)}.#{ext}"))
    else
      folder = year ? "#{title} (#{year})" : title
      File.join(sanitize(author), sanitize(folder), sanitize("#{title} - #{author}.#{ext}"))
    end
  end

  def sanitize(component)
    name = component.to_s.unicode_normalize(:nfc)
    name = name.gsub(":", " -").gsub(%r{[/\\*?"<>|[:cntrl:]]}, "_")
    name = name.sub(/\A\.+/, "").sub(/[. ]+\z/, "")
    name = truncate(name)
    name = name.sub(/[. ]+\z/, "")
    name = "Unknown" if name.empty?
    name = name.sub(/\A[^.]*/) { |stem| "#{stem}_" } if RESERVED_NAMES.include?(name[/\A[^.]*/].strip.upcase)
    name
  end

  def comic_path(series, position, title, ext)
    number = "#{series} ##{format_position(position, 3)}" if position
    file = [ number, (title unless number && placeholder_title?(title, series, position)) ].compact
    file = [ series, title ] unless number
    File.join(sanitize(series), sanitize("#{file.join(' - ')}.#{ext}"))
  end

  # A title that only repeats the series and number ("Saga #7", "Saga 007"), as a file with no title gets.
  def placeholder_title?(title, series, position)
    title.match?(/\A#{Regexp.escape(series)}\s*#?\s*0*#{Regexp.escape(format_position(position, 1))}\z/i)
  end

  def series_label(series, position, title, pad:)
    position ? "#{series} #{format_position(position, pad)} - #{title}" : "#{series} - #{title}"
  end

  # 1 -> "01", 1.5 -> "01.5"
  def format_position(position, width)
    whole, fraction = position.to_d.to_s("F").split(".")
    fraction = nil if fraction.to_i.zero?
    [ whole.rjust(width, "0"), fraction ].compact.join(".")
  end

  # Keeps a short trailing extension intact.
  def truncate(name)
    return name if name.bytesize <= MAX_BYTES

    ext = name[EXTENSION].to_s
    stem = name.delete_suffix(ext)
    stem = stem.byteslice(0, MAX_BYTES - ext.bytesize).scrub("")
    stem + ext
  end
end
