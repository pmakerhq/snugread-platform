require "zlib"

module Dictionaries
  # Random access to a .dict.dz file: gzip whose extra field lists pieces that decompress on their own, so an article
  # never costs more than the pieces it is in (man dictzip). A plain gzip file has no such list and is refused.
  class Dictzip
    FEXTRA = 4
    FHCRC = 2
    FNAME = 8
    FCOMMENT = 16

    def initialize(path)
      @path = path
      File.open(path, "rb") { read_header(_1) }
    end

    def read(offset, size)
      first = offset / @length
      last = [ (offset + size - 1) / @length, @sizes.size - 1 ].min
      return "" if size.zero? || first > last

      text = File.open(@path, "rb") do |file|
        file.seek(@start + @sizes.first(first).sum)
        (first..last).map { inflate(file.read(@sizes[_1])) }.join
      end
      text.byteslice(offset - (first * @length), size).to_s
    end

    private

    def read_header(file)
      magic, method, flags = file.read(10).to_s.unpack("nCC")
      raise Unreadable, :not_dictzip unless magic == 0x1f8b && method == 8 && flags.anybits?(FEXTRA)

      extra = file.read(file.read(2).unpack1("v")).to_s
      version, @length, count = pieces(extra)&.unpack("vvv")
      raise Unreadable, :not_dictzip unless version == 1 && @length.positive?

      @sizes = pieces(extra).unpack("x6v#{count}")
      file.gets("\0", 1024) if flags.anybits?(FNAME)
      file.gets("\0", 1.megabyte) if flags.anybits?(FCOMMENT)
      file.read(2) if flags.anybits?(FHCRC)
      @start = file.pos
      raise Unreadable, :damaged if @sizes.include?(nil) || @start + @sizes.sum > file.size
    rescue NoMethodError, TypeError # a header cut short
      raise Unreadable, :damaged
    end

    # The "RA" (random access) subfield of the gzip extra field.
    def pieces(extra)
      while extra.bytesize >= 4
        id, length = extra.unpack("a2v")
        return extra.byteslice(4, length) if id == "RA"

        extra = extra.byteslice((4 + length)..).to_s
      end
    end

    # A piece never holds more than it says: a file made to expand without end stops there, 1 KB of it at a time.
    def inflate(data)
      text = "".b
      zlib = Zlib::Inflate.new(-Zlib::MAX_WBITS)
      input = StringIO.new(data.to_s)
      while text.bytesize < @length && (part = input.read(1024))
        text << zlib.inflate(part)
      end
      text.byteslice(0, @length)
    rescue Zlib::Error
      raise Unreadable, :damaged
    ensure
      zlib&.close
    end
  end
end
