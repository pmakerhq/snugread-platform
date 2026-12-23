module Extractors
  class Mobi
    # Record 0 of a MOBI/AZW3: PalmDOC header, MOBI header and the optional EXTH block. Parses a
    # binary string; every offset and length is bounds-checked, anything off raises mobi_malformed.
    # Offsets are counted from the start of record 0, as in https://wiki.mobileread.com/wiki/MOBI.
    class Header
      NONE = 0xFFFFFFFF
      MOBI_START = 16
      EXTH_FLAG = 0x40
      # Windows language id (low byte of the MOBI locale) => BCP 47 primary tag.
      LOCALES = { 4 => "zh", 6 => "da", 7 => "de", 8 => "el", 9 => "en", 10 => "es", 11 => "fi", 12 => "fr", 14 => "hu",
                  16 => "it", 17 => "ja", 19 => "nl", 20 => "no", 21 => "pl", 22 => "pt", 25 => "ru", 29 => "sv" }.freeze

      attr_reader :compression, :text_length, :text_records, :encryption, :first_image, :extra_flags, :exth

      def initialize(bytes)
        @bytes = bytes.b
        raise malformed if @bytes.bytesize < MOBI_START + 8 || @bytes.byteslice(MOBI_START, 4) != "MOBI"

        @compression = u16(0)
        @text_length = u32(4)
        @text_records = u16(8)
        @encryption = u16(12)
        @length = u32(MOBI_START + 4)
        raise malformed if @length < 0x74 || MOBI_START + @length > @bytes.bytesize

        @encoding = u32(MOBI_START + 12)
        @locale = u32(0x5C)
        @first_image = u32(0x6C)
        @extra_flags = @length >= 0xE4 ? u16(0xF2) : 0
        @exth = Hash.new { |hash, key| hash[key] = [] }
        parse_exth if u32(0x80).anybits?(EXTH_FLAG)
      end

      def drm? = encryption != 0

      def kf8? = u32(0x24) >= 8

      # Record (counted from this header) of the table splitting the text into HTML, CSS and SVG. KF8 only.
      def flow_table = u32(0xC0)

      def full_name
        offset = u32(0x54)
        length = u32(0x58)
        return if length.zero?
        raise malformed if offset + length > @bytes.bytesize

        decode(@bytes.byteslice(offset, length))
      end

      def locale_language = LOCALES[@locale & 0xFF]

      # Values of an EXTH record type, decoded to UTF-8.
      def texts(type) = @exth.fetch(type, []).map { decode(_1) }

      # First value of an EXTH record type read as a big-endian integer, nil when absent.
      def integer(type)
        value = @exth.fetch(type, []).first
        value.unpack1("N") if value&.bytesize == 4
      end

      def decode(raw)
        text = raw.dup.force_encoding(@encoding == 1252 ? Encoding::Windows_1252 : Encoding::UTF_8)
        text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
      end

      private

      def parse_exth
        start = MOBI_START + @length
        raise malformed unless @bytes.byteslice(start, 4) == "EXTH"

        limit = [ start + u32(start + 4), @bytes.bytesize ].min
        position = start + 12
        u32(start + 8).times do
          break if position + 8 > limit

          type = u32(position)
          size = u32(position + 4)
          raise malformed if size < 8 || position + size > limit

          @exth[type] << @bytes.byteslice(position + 8, size - 8)
          position += size
        end
      end

      def u16(offset) = read(offset, 2).unpack1("n")
      def u32(offset) = read(offset, 4).unpack1("N")

      def read(offset, length)
        data = @bytes.byteslice(offset, length)
        raise malformed if data.nil? || data.bytesize < length

        data
      end

      def malformed = UnreadableFile.new(:mobi_malformed)
    end
  end
end
