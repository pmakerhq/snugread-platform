module Extractors
  class Mobi
    # Sections of a MOBI/AZW3 numbered and weighed as the web reader does (foliate-js mobi.js), so that
    # "section/N" and totalProgression mean the same here. Yields [ html, size in bytes ].
    #
    # MOBI 6: the text is cut at each <mbp:pagebreak>. KF8: each section is a skeleton document followed by the
    # fragments that go into it; one without fragments is not counted (size 0). A combined file is read from
    # its KF8 half, like the reader.
    # ponytail: skeletons are found by their XML/HTML prolog instead of through the INDX tables. A book this
    # splits differently gives other positions than the reader's: Books::ReadText sees it and returns less.
    class Sections
      include Enumerable

      KF8_BOUNDARY = 121
      PAGEBREAK = /<\s*(?:mbp:)?pagebreak[^>]*>/in
      DOCUMENT = /(?:<\?xml[^>]*>\s*)?(?:<!DOCTYPE[^>]*>\s*)?<html[\s>]/in

      def initialize(file)
        @db = PalmDb.new(file)
        @start = 0
        @header = Header.new(@db.record_zero)
        return if @header.kf8?

        boundary = @header.integer(KF8_BOUNDARY)
        return unless boundary && @db.record_size(boundary)

        @header = Header.new(@db.record(boundary))
        @start = boundary
      end

      def each
        text = Text.new(@db, @header, start: @start).bytes
        text = text.byteslice(0, html_length(text)) if @header.kf8?
        starts = [ 0 ]
        text.scan(@header.kf8? ? DOCUMENT : PAGEBREAK) { starts << $~.begin(0) }
        starts.shift if @header.kf8? && starts[1] == 0
        starts.each_with_index do |from, index|
          bytes = text.byteslice(from, (starts[index + 1] || text.bytesize) - from)
          counted = !@header.kf8? || bytes.rpartition(%r{</html>}in).last.match?(/\S/n)
          yield [ @header.decode(bytes), counted ? bytes.bytesize : 0 ]
        end
      end

      private

      # The HTML is the first flow of the text; style sheets and SVG images follow it.
      def html_length(text)
        table = @db.record(@start + @header.flow_table) if @db.record_size(@start + @header.flow_table)
        table&.start_with?("FDST") ? table.byteslice(16, 4).unpack1("N") : text.bytesize
      end
    end
  end
end
