require "zlib"

module Dictionaries
  # The files of a StarDict dictionary: .ifo (description), .idx (sorted words, each with the place of its article),
  # .dict (the articles) and an optional .syn (other spellings and inflected forms). The word lists are read once, in
  # small pieces, to build the index; articles are read one at a time.
  # Format: https://github.com/huzheng001/stardict-3/blob/master/dict/doc/StarDictFileFormat
  class Stardict
    MAGIC = "StarDict's dict ifo file"
    MAX_DESCRIPTION = 64.kilobytes
    MAX_LIST = 512.megabytes
    MAX_WORD = 1024
    MAX_ARTICLE = 256.kilobytes
    CHUNK = 256.kilobytes

    attr_reader :path

    def initialize(ifo)
      @path = Pathname(ifo)
    end

    def description? = file(".ifo").present? && description.present?
    def name = description["bookname"].presence || @path.basename(".ifo").to_s
    def words = description["wordcount"].to_i
    # The type of each part of an article, nil when every article says its own.
    def types = description["sametypesequence"].presence

    # Changes when any of the files does.
    def fingerprint
      [ @path.to_s ] + [ ".ifo", ".idx", ".idx.gz", ".dict", ".dict.dz", ".syn", ".syn.dz" ].filter_map do |extension|
        stat = file(extension)&.stat
        "#{extension} #{stat.size} #{stat.mtime.to_f}" if stat
      end
    end

    # Yields each word with the offset and size of its article, in the order of the file.
    def each_word
      wide = description["idxoffsetbits"] == "64"
      records(list(".idx", ".idx.gz") || raise(Unreadable, :missing_file), wide ? 12 : 8) do |word, place|
        yield word, *place.unpack(wide ? "Q>N" : "NN")
      end
    end

    # Yields each other spelling with the position of its word in each_word.
    def each_synonym
      synonyms = list(".syn", ".syn.dz") or return
      records(synonyms, 4) { |word, position| yield word, position.unpack1("N") }
    end

    def article(offset, size) = articles.read(offset, [ size, MAX_ARTICLE ].min)

    # Raises when the articles cannot be read, so that it is known before the first lookup.
    def articles
      @articles ||= if (plain = file(".dict")) then PlainFile.new(plain)
      elsif (compressed = file(".dict.dz")) then Dictzip.new(compressed)
      else raise Unreadable, :missing_file
      end
    end

    PlainFile = Data.define(:path) do
      def read(offset, size) = File.binread(path, size, offset).to_s
    end

    private

    # A file of this dictionary, unless a link takes it out of the dictionaries folder.
    def file(extension)
      candidate = @path.sub_ext(extension)
      candidate if candidate.file? && candidate.realpath.to_s.start_with?("#{Dictionaries.root.realpath}/")
    end

    def description
      @description ||= begin
        first, *lines = File.binread(@path, MAX_DESCRIPTION).to_s.force_encoding("UTF-8").scrub.delete_prefix("\uFEFF").lines(chomp: true)
        first.to_s.start_with?(MAGIC) ? lines.filter_map { _1.split("=", 2) if _1.include?("=") }.to_h.transform_values(&:strip) : {}
      end
    end

    def list(plain, compressed)
      if (path = file(plain)) then ->(&block) { File.open(path, "rb", &block) }
      elsif (path = file(compressed)) then ->(&block) { Zlib::GzipReader.open(path, &block) }
      end
    end

    # A word, a zero byte, then a fixed number of bytes, again and again.
    def records(list, tail)
      list.call do |io|
        buffer = "".b
        total = 0
        while (chunk = io.read(CHUNK))
          raise Unreadable, :too_large if (total += chunk.bytesize) > MAX_LIST

          buffer << chunk
          start = 0
          while (stop = buffer.byteindex("\0", start)) && stop + tail < buffer.bytesize
            raise Unreadable, :damaged if stop - start > MAX_WORD

            yield buffer.byteslice(start, stop - start).force_encoding("UTF-8").scrub, buffer.byteslice(stop + 1, tail)
            start = stop + 1 + tail
          end
          buffer = buffer.byteslice(start..)
          raise Unreadable, :damaged if buffer.bytesize > MAX_WORD + tail + 1
        end
        raise Unreadable, :damaged unless buffer.empty?
      end
    rescue Zlib::Error
      raise Unreadable, :damaged
    end
  end
end
