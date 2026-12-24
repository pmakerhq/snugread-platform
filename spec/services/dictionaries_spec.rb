require "rails_helper"

RSpec.describe Dictionaries, :dictionaries do
  def dictionary(path = "en/words/words.ifo", entries = { "house" => "A building." }, **)
    build_stardict(dictionaries_root.join(path), entries, **)
    DictionaryIndexJob.perform_now
    described_class.all.sole
  end

  def look_up(word, language: "en") = Dictionaries::Lookup.new(word, book: build(:book, language:)).definitions
  def headwords(...) = look_up(...).map(&:headword)

  describe "finding a word" do
    it "reads its article, plain or compressed" do
      long = "It goes on. " * 40
      { "plain" => false, "compressed" => true }.each do |name, compressed|
        build_stardict(dictionaries_root.join("en", name, "#{name}.ifo"), { "ant" => long, "bee" => "An insect\nthat <flies>", "cat" => "Purrs" }, name:, compressed:)
      end
      DictionaryIndexJob.perform_now

      expect(look_up("bee").map { [ _1.source, _1.html ] }).to eq([ "compressed", "plain" ].map { [ _1, "<p>An insect<br>that &lt;flies&gt;</p>" ] })
      expect(look_up("ant").map(&:html).uniq).to eq([ "<p>#{long.strip}</p>" ])
      expect(look_up("cat").map(&:html).uniq).to eq([ "<p>Purrs</p>" ])
      expect(look_up("dog")).to eq([])
    end

    it "ignores case, accents and what a selection takes with the word, and prefers the exact spelling" do
      dictionary("fr/mots/mots.ifo", { "côte" => "Rivage", "côté" => "Flanc", "homme" => "Humain", "Œuvre" => "Travail", "aujourd'hui" => "Ce jour" })

      expect(headwords("« Côté »,", language: "fr")).to eq([ "côté" ])
      expect(headwords("cote", language: "fr")).to contain_exactly("côte", "côté")
      expect(headwords("l’homme", language: "fr")).to eq([ "homme" ])
      expect(headwords("oeuvre", language: "fr")).to eq([ "Œuvre" ])
      expect(headwords("aujourd’hui", language: "fr")).to eq([ "aujourd'hui" ])
    end

    it "finds inflected words, from the list of the dictionary first" do
      dictionary("en/words/words.ifo", { "study" => "To learn", "go" => "To move", "universe" => "Everything", "university" => "A school" }, synonyms: { "went" => "go" })

      expect(headwords("studies")).to eq([ "study" ])
      expect(headwords("Went")).to eq([ "go" ])
      expect(headwords("universities")).to eq([ "university" ])
      expect(headwords("study's")).to eq([ "study" ])
    end

    it "gives every entry of a word" do
      build_stardict(dictionaries_root.join("a.ifo"), { "bow" => "A weapon", "Bow" => "A district" })
      DictionaryIndexJob.perform_now

      expect(headwords("BOW")).to contain_exactly("bow", "Bow")
      expect(headwords("bow")).to eq([ "bow" ])
    end

    it "refuses what is not a word" do
      expect([ "", "…", "a" * 101 ].map { Dictionaries::Lookup.new(_1, book: build(:book)).valid? }).to all(be(false))
    end
  end

  describe "the language of a dictionary" do
    it "is its first folder, and limits it to the books in that language" do
      dictionary("fr/mots/mots.ifo", { "chat" => "Félin" })

      expect(described_class.all.sole).to have_attributes(name: "Test dictionary", language: "fr", words: 1)
      expect([ "fr", "fr-CA", nil, "en" ].map { headwords("chat", language: _1) }).to eq([ [ "chat" ], [ "chat" ], [ "chat" ], [] ])
    end

    it "is unknown outside of a language folder: the dictionary serves every book" do
      dictionary("webster/webster.ifo", { "cat" => "Purrs", "cats" => "Several" })

      expect(described_class.all.sole.language).to be_nil
      expect(headwords("cat", language: "de")).to eq([ "cat" ])
    end
  end

  describe "HTML articles" do
    it "keeps the formatting and drops everything else" do
      html = '<h3>Noun</h3><p style="position:fixed" onclick="x()">A <b>pet</b><script>alert(1)</script><img src=x onerror=alert(1)></p><a href="https://example.com">more</a><style>p{}</style><iframe src="/"></iframe>'
      dictionary("en/a.ifo", { "cat" => html }, types: "h")

      expect(look_up("cat").sole.html).to eq("<div><p>Noun</p><p>A <b>pet</b></p>more</div>")
    end

    it "reads articles made of several parts and skips sounds and pictures" do
      dictionary("en/a.ifo", { "cat" => "tkæt\0mPurrs\0W#{[ 4 ].pack("N")}RIFFxA <i>pet</i>\nat home\0" }, types: nil)
      expect(look_up("cat").sole.html).to eq("<p>[kæt]</p><p>Purrs</p><div>A <i>pet</i><br>at home</div>")
    end

    it "reads the parts of a dictionary that gives the types once" do
      dictionary("en/a.ifo", { "cat" => "kæt\0<b>Purrs</b>" }, types: "th")
      expect(look_up("cat").sole.html).to eq("<p>[kæt]</p><div><b>Purrs</b></div>")
    end
  end

  describe "files that cannot be used" do
    def error(&)
      ifo = build_stardict(dictionaries_root.join("en/bad/bad.ifo"), { "cat" => "Purrs", "dog" => "Barks" })
      yield ifo
      DictionaryIndexJob.perform_now
      described_class.all.sole.then { [ _1.state, _1.error ] }
    end

    it "says so when a file is missing" do
      expect(error { _1.sub_ext(".dict").delete }).to eq([ :unreadable, "missing_file" ])
    end

    it "says so when the word list is damaged" do
      expect(error { File.binwrite(_1.sub_ext(".idx"), "cat\0\0\0") }).to eq([ :unreadable, "damaged" ])
      expect(Dictionaries::Index.root.children.map(&:extname)).to eq([ ".error" ])
    end

    it "says so when the word list has no end" do
      expect(error { File.binwrite(_1.sub_ext(".idx"), "a" * 5000) }).to eq([ :unreadable, "damaged" ])
    end

    it "says so when the articles are in a plain gzip file, which cannot be read in pieces" do
      expect(error { |ifo| ifo.sub_ext(".dict").delete && Zlib::GzipWriter.open(ifo.sub_ext(".dict.dz")) { _1.write("Purrs") } }).to eq([ :unreadable, "not_dictzip" ])
    end

    it "says so when the compressed file is cut short" do
      expect(error { |ifo| ifo.sub_ext(".dict").delete && File.binwrite(ifo.sub_ext(".dict.dz"), dictzip("Purrs" * 100, 50).first(120)) }).to eq([ :unreadable, "damaged" ])
    end

    it "says so when the word list is too large" do
      stub_const("Dictionaries::Stardict::MAX_LIST", 10)
      expect(error { nil }).to eq([ :unreadable, "too_large" ])
    end

    it "tries again once the files changed" do
      ifo = build_stardict(dictionaries_root.join("a.ifo"), { "cat" => "Purrs" })
      articles = ifo.sub_ext(".dict")
      articles.rename("#{articles}.part")
      DictionaryIndexJob.perform_now
      expect(described_class.all.sole.state).to eq(:unreadable)

      Pathname("#{articles}.part").rename(articles)
      expect(described_class.all.sole.state).to eq(:waiting)
      DictionaryIndexJob.perform_now
      expect(described_class.all.sole.state).to eq(:ready)
    end

    it "never leaves the dictionaries folder" do
      outside = build_stardict(dictionaries_dir.join("outside/secret.ifo"), { "cat" => "Purrs" })
      File.symlink(outside, dictionaries_root.join("linked.ifo"))
      File.symlink(outside.dirname, dictionaries_root.join("folder"))
      dictionaries_root.join("other.ifo").write("Not a dictionary")

      expect(described_class.all).to be_empty
    end

    it "stops reading a compressed piece at its announced size" do
      bomb = dictionaries_root.join("bomb.dz")
      File.binwrite(bomb, dictzip("a" * 10_000_000, 50_000).tap { _1.setbyte(18, 100) && _1.setbyte(19, 0) })
      expect(Dictionaries::Dictzip.new(bomb).read(0, 1000).bytesize).to be <= 1100
    end
  end

  describe "the index" do
    it "is forgotten with its dictionary" do
      dictionary
      expect(Dictionaries::Index.root.children.size).to eq(1)
      dictionaries_root.join("en").rmtree
      DictionaryIndexJob.perform_now
      expect(Dictionaries::Index.root.children).to be_empty
    end

    it "is asked for once per set of new dictionaries" do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      build_stardict(dictionaries_root.join("a.ifo"), { "cat" => "Purrs" })
      expect { 2.times { described_class.prepare } }.to have_enqueued_job(DictionaryIndexJob).once

      DictionaryIndexJob.perform_now
      expect { described_class.prepare }.not_to have_enqueued_job
    end
  end
end
