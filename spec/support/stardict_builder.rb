require "zlib"

# Writes small StarDict dictionaries: generated on the fly, nothing committed.
module StardictBuilder
  # entries: { word => article }. types nil: every article says its own types. synonyms: { spelling => word }.
  # compressed: a .dict.dz made of pieces of `piece` bytes, as dictzip writes them.
  def build_stardict(ifo, entries, name: "Test dictionary", types: "m", synonyms: {}, compressed: false, piece: 50)
    base = ifo.to_s.delete_suffix(".ifo")
    FileUtils.mkdir_p(File.dirname(base))
    words = entries.sort_by { |word, _| word.downcase }
    articles = "".b
    index = words.map do |word, article|
      place = [ articles.bytesize, article.bytesize ]
      articles << article.b
      "#{word}\0".b + place.pack("NN")
    end
    File.binwrite("#{base}.idx", index.join)
    compressed ? File.binwrite("#{base}.dict.dz", dictzip(articles, piece)) : File.binwrite("#{base}.dict", articles)
    if synonyms.any?
      File.binwrite("#{base}.syn", synonyms.sort.map { |spelling, word| "#{spelling}\0".b + [ words.index { _1.first == word } ].pack("N") }.join)
    end
    File.write("#{base}.ifo", [ "StarDict's dict ifo file", "version=2.4.2", "wordcount=#{words.size}", "idxfilesize=#{File.size("#{base}.idx")}",
                                "bookname=#{name}", ("sametypesequence=#{types}" if types) ].compact.join("\n"))
    Pathname("#{base}.ifo")
  end

  def dictzip(data, piece)
    zlib = Zlib::Deflate.new(9, -Zlib::MAX_WBITS)
    pieces = (0...data.bytesize).step(piece).map { zlib.deflate(data.byteslice(_1, piece), Zlib::FULL_FLUSH) }
    extra = [ 1, piece, pieces.size, *pieces.map(&:bytesize) ].pack("v*")
    header = [ 0x1f8b, 8, 4 | 8, 0, 2, 3 ].pack("nCCVCC") + [ extra.bytesize + 4 ].pack("v") + "RA" + [ extra.bytesize ].pack("v") + extra + "test.dict\0"
    header.b + pieces.join + zlib.finish + [ Zlib.crc32(data), data.bytesize ].pack("VV")
  end
end

# Throwaway dictionaries folder for specs tagged :dictionaries.
RSpec.shared_context "with dictionaries" do
  let(:dictionaries_dir) { Pathname(Dir.mktmpdir("snugread-dictionaries")).realpath }
  let(:dictionaries_root) { dictionaries_dir.join("dictionaries").tap(&:mkpath) }

  before do
    allow(Dictionaries).to receive(:root).and_return(dictionaries_root)
    allow(Dictionaries::Index).to receive(:root).and_return(dictionaries_dir.join("cache"))
  end

  after { FileUtils.rm_rf(dictionaries_dir) }
end

RSpec.configure do |config|
  config.include StardictBuilder
  config.include_context "with dictionaries", :dictionaries
end
