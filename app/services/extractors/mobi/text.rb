module Extractors
  class Mobi
    # Text records of a MOBI/AZW3: PalmDOC (LZ77) or uncompressed, trailing entries stripped, joined
    # and decoded to UTF-8 HTML. Hostile input: every back reference and the output size are bounded.
    # DRM and HUFF/CDIC raise Unsupported (callers leave the word count blank).
    class Text
      class Unsupported < StandardError; end

      NO_COMPRESSION = 1
      PALMDOC = 2
      MAX_BYTES = 50.megabytes

      # start: record of the header, 0 except for the KF8 half of a combined file.
      def initialize(db, header, start: 0)
        @db = db
        @header = header
        @start = start
      end

      def html = @header.decode(bytes)

      def bytes
        raise Unsupported if @header.drm? || ![ NO_COMPRESSION, PALMDOC ].include?(@header.compression)
        raise UnreadableFile.new(:mobi_malformed) if @header.text_length > MAX_BYTES

        text = +"".b
        (1..[ @header.text_records, @db.count - @start - 1 ].min).each do |index|
          record = strip_trailing(@db.record(@start + index))
          text << (@header.compression == PALMDOC ? inflate(record) : record)
          raise UnreadableFile.new(:mobi_malformed) if text.bytesize > MAX_BYTES
        end
        text
      end

      private

      # Trailing entries: one per set bit from bit 1 up (backward varint holding its own size),
      # then bit 0 (multibyte overlap, size in the low 2 bits of the last byte).
      def strip_trailing(record)
        flags = @header.extra_flags
        size = record.bytesize
        (flags >> 1).digits(2).each do |bit|
          size -= entry_size(record, size) if bit == 1
        end
        size -= (record.getbyte(size - 1) & 3) + 1 if flags.odd? && size.positive?
        raise UnreadableFile.new(:mobi_malformed) if size.negative?

        record.byteslice(0, size)
      end

      def entry_size(record, end_at)
        result = 0
        shift = 0
        while end_at.positive? && shift < 28
          byte = record.getbyte(end_at - 1)
          result |= (byte & 0x7F) << shift
          shift += 7
          end_at -= 1
          break if byte.anybits?(0x80)
        end
        result
      end

      def inflate(data)
        out = "".b
        i = 0
        while i < data.bytesize
          byte = data.getbyte(i)
          i += 1
          case byte
          when 0, 9..0x7F then out << byte.chr
          when 1..8
            out << data.byteslice(i, byte).to_s
            i += byte
          when 0x80..0xBF
            pair = (byte << 8) | data.getbyte(i).to_i
            i += 1
            distance = (pair >> 3) & 0x7FF
            raise UnreadableFile.new(:mobi_malformed) if distance.zero? || distance > out.bytesize

            ((pair & 7) + 3).times { out << out.getbyte(-distance) }
          else out << " " << (byte ^ 0x80).chr
          end
        end
        out
      end
    end
  end
end
