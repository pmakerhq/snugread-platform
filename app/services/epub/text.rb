module Epub
  # Encoding of the XML/XHTML entries of an EPUB: what they declare, what the bytes really are,
  # and the conversion to UTF-8. Only UTF-8, UTF-16 with BOM, the declared encoding and
  # Windows-1252 are considered.
  module Text
    BOM = "\xEF\xBB\xBF".b.freeze
    DECLARATION = /\A\s*<\?xml\s[^>]*?\?>/m
    ENCODING_ATTRIBUTE = /\bencoding\s*=\s*["']([^"']+)["']/i
    FALLBACK = "Windows-1252".freeze
    UTF8_NAMES = %w[ utf-8 utf8 ].freeze

    module_function

    # nil when the entry is fine, else a short description of the defect.
    def problem(bytes)
      bytes = bytes.b
      declared = declared_encoding(bytes)
      utf8 = valid_utf8?(bytes)
      if declared.nil?
        return "no encoding declared, bytes are not UTF-8" unless utf8
        "no encoding declared" if declaration?(bytes) || !bytes.ascii_only?
      elsif UTF8_NAMES.include?(declared.downcase)
        "declares UTF-8, bytes are not" unless utf8
      elsif utf8 && !bytes.ascii_only?
        "declares #{declared}, bytes are UTF-8"
      else
        "declares #{declared}"
      end
    end

    # [text in UTF-8 without BOM, name of the source encoding]
    def to_utf8(bytes)
      bytes = bytes.b
      return [ bytes.byteslice(2..).force_encoding("UTF-16").encode("UTF-8"), "UTF-16" ] if bytes.start_with?("\xFF\xFE".b, "\xFE\xFF".b)

      bytes = bytes.delete_prefix(BOM)
      return [ bytes.dup.force_encoding("UTF-8"), "UTF-8" ] if valid_utf8?(bytes)

      declared = declared_encoding(bytes)
      if declared && (encoding = find_encoding(declared)) && encoding != Encoding::UTF_8
        text = bytes.dup.force_encoding(encoding)
        return [ text.encode("UTF-8"), encoding.name ] if text.valid_encoding?
      end
      # Mixed content: keep what is valid UTF-8, read only the stray bytes as Windows-1252.
      text = bytes.dup.force_encoding("UTF-8").scrub { |bad| bad.dup.force_encoding(FALLBACK).encode("UTF-8", invalid: :replace, undef: :replace) }
      [ text, FALLBACK ]
    end

    # Declares UTF-8 in the XML declaration (added when missing) and in the HTML meta tags of the head.
    def declare_utf8(text)
      declaration = text[DECLARATION]
      text = if declaration
        version = declaration[/\bversion\s*=\s*["']([^"']+)["']/i, 1] || "1.0"
        standalone = declaration[/\bstandalone\s*=\s*["']([^"']+)["']/i, 1]
        text.sub(DECLARATION, %(<?xml version="#{version}" encoding="UTF-8"#{%( standalone="#{standalone}") if standalone}?>))
      else
        %(<?xml version="1.0" encoding="UTF-8"?>\n#{text})
      end
      head_end = text.index(%r{</head>}i) || 0
      head = text[0, head_end].gsub(/(<meta\b[^>]*?\bcharset\s*=\s*["']?)[\w-]+/i) { "#{$1}UTF-8" }
      head + text[head_end..]
    end

    def declared_encoding(bytes)
      declaration = bytes.b.delete_prefix(BOM)[DECLARATION] or return
      declaration[ENCODING_ATTRIBUTE, 1]
    end

    def declaration?(bytes) = bytes.b.delete_prefix(BOM).match?(DECLARATION)
    def valid_utf8?(bytes) = bytes.b.delete_prefix(BOM).force_encoding("UTF-8").valid_encoding?

    def find_encoding(name)
      Encoding.find(name)
    rescue ArgumentError
      nil
    end
  end
end
