module Dictionaries
  # An article of a StarDict dictionary as HTML that is safe to show: text and simple formatting only, no link, image,
  # style or script. Its parts are typed by a letter (https://github.com/huzheng001/stardict-3, "sametypesequence").
  class Article
    TEXT = %w[ m l w y n t k ].freeze
    PHONETIC = "t".freeze
    MARKUP = %w[ h g x ].freeze
    # XDXF and Pango text is laid out with line breaks, as plain text is.
    KEEPS_LINES = %w[ g x ].freeze
    TAGS = %w[ p br hr div span b strong i em u s small sub sup ul ol li dl dt dd blockquote q abbr table thead tbody tr td th ].freeze

    # Other tags only lose their markers; the content of these is not text.
    REMOVED = "script, style, template, noscript, iframe, object, svg, math, title, textarea, select".freeze

    # Also for what Wiktionary answers. Headings become paragraphs: they would break the outline of the page.
    def self.sanitize(html)
      page = Nokogiri::HTML5.fragment(html)
      page.css(REMOVED).each(&:remove)
      page.css("h1, h2, h3, h4, h5, h6").each { _1.name = "p" }
      Rails::HTML5::SafeListSanitizer.new.sanitize(page.to_html, tags: TAGS, attributes: %w[ lang dir ]).to_s.strip
    end

    def initialize(data, types: nil)
      @data = data.b
      @types = types
    end

    def to_html = parts.filter_map { |type, content| part(type, content.dup.force_encoding("UTF-8").scrub.strip) }.join.html_safe

    private

    def part(type, content)
      return if content.empty?

      if TEXT.include?(type)
        content = "[#{content.delete_prefix("[").delete_suffix("]")}]" if type == PHONETIC
        "<p>#{lines(ERB::Util.html_escape(content))}</p>"
      elsif MARKUP.include?(type)
        html = self.class.sanitize(KEEPS_LINES.include?(type) ? lines(content) : content)
        "<div>#{html}</div>" if html.present?
      end
    end

    def lines(text) = text.gsub(/\r?\n/, "<br>")

    # [ [ type, content ] ]. An upper case type holds a file (sound, picture) after its size, a lower case one ends with
    # a zero byte; the last part of a dictionary that gives the types once has neither.
    def parts
      parts = []
      types = @types&.chars
      until @data.empty? || types&.empty?
        type = types ? types.shift : take(1)
        content = if types&.empty? then take(@data.bytesize)
        elsif type.match?(/[[:upper:]]/) then take(take(4).unpack1("N").to_i)
        else take((@data.index("\0".b) || @data.bytesize) + 1).delete_suffix("\0".b)
        end
        parts << [ type, content ]
      end
      parts
    end

    def take(size)
      taken = @data.byteslice(0, size)
      @data = @data.byteslice(size..).to_s
      taken
    end
  end
end
