module Extractors
  class Mobi
    # PalmDB container: a 78-byte header, then a table of record offsets. Only the table and the
    # records asked for are read, never the whole file. Every offset is checked against the file size.
    class PalmDb
      HEADER_SIZE = 78
      MAX_RECORD_ZERO = 1.megabyte

      attr_reader :name, :count

      def initialize(file)
        @file = file
        @size = file.size
        head = read_at(0, HEADER_SIZE)
        raise malformed unless head.byteslice(60, 8) == "BOOKMOBI"

        @name = head.byteslice(0, 32).sub(/\0.*\z/m, "")
        @count = head.unpack1("@76n")
        table_end = HEADER_SIZE + (8 * @count)
        raise malformed if @count.zero? || table_end > @size

        @offsets = read_at(HEADER_SIZE, 8 * @count).unpack("N*").each_slice(2).map(&:first)
        raise malformed unless @offsets.first >= table_end && @offsets.last <= @size && @offsets.each_cons(2).all? { _1 <= _2 }
      end

      def record_size(index)
        return unless index.is_a?(Integer) && index >= 0 && index < @count

        (@offsets[index + 1] || @size) - @offsets[index]
      end

      def record(index) = read_at(@offsets[index], record_size(index))

      def record_zero
        raise malformed unless record_size(0) <= MAX_RECORD_ZERO

        record(0)
      end

      private

      def read_at(offset, length)
        data = length.zero? ? "".b : @file.pread(length, offset)
        raise malformed if data.bytesize < length

        data
      rescue EOFError
        raise malformed
      end

      def malformed = UnreadableFile.new(:mobi_malformed)
    end
  end
end
