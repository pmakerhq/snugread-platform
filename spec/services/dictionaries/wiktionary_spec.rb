require "rails_helper"

RSpec.describe Dictionaries::Wiktionary, :dictionaries do
  let(:book) { build(:book, language: "en", title: "Emma") }
  let(:page) do
    <<~HTML
      <h2>French</h2><h3>Noun</h3><ol><li>Not this language</li></ol>
      <h2>English</h2>
      <h3>Pronunciation</h3><ul><li>/ˈlaɪt.haʊs/</li></ul>
      <h3>Noun</h3><p><b>lighthouse</b></p><ol><li>A <a href="/x">tower</a> with a light<ul><li>1819, a quotation</li></ul></li><li></li></ol>
      <h4>Synonyms</h4><ul><li>beacon</li></ul>
      <h3>Verb</h3><ol><li>To light<script>alert(1)</script></li></ol>
      <h2>Irish</h2><h3>Noun</h3><ol><li>Not this one either</li></ol>
    HTML
  end

  def stub_page(word, extract, edition: "en")
    stub_request(:get, "https://#{edition}.wiktionary.org/w/api.php").with(query: hash_including("titles" => word))
      .to_return(body: { query: { pages: [ { title: word, extract: }.compact ] } }.to_json)
  end

  def look_up(word) = Dictionaries::Lookup.new(word, book:)

  it "sends nothing unless an admin allowed it" do
    expect(look_up("lighthouse").definitions).to eq([])
    expect(a_request(:any, /./)).not_to have_been_made
  end

  context "when an admin allowed it" do
    before { Setting.instance.update!(wiktionary_lookup: true) }

    it "gives the senses in the language of the book, without quotations, links or scripts" do
      stub_page("lighthouse", page)
      definition = look_up("Lighthouse,").tap { stub_page("Lighthouse", nil) }.definitions.sole

      expect(definition).to have_attributes(headword: "lighthouse", source: "Wiktionary", url: "https://en.wiktionary.org/wiki/lighthouse")
      expect(definition.html).to eq("<p><b>Noun</b></p><ol><li>A tower with a light</li></ol><p><b>Verb</b></p><ol><li>To light</li></ol>")
    end

    it "sends the word alone" do
      stub_page("lighthouse", page)
      look_up("lighthouse").definitions

      expect(a_request(:get, /./).with { |request|
        request.uri.query_values.keys.sort == %w[ action format formatversion prop redirects titles ] && request.headers["User-Agent"].start_with?("SnugRead/") && request.headers.keys.exclude?("Cookie")
      }).to have_been_made.once
    end

    it "asks the edition in the language of the reader" do
      stub_page("lighthouse", "<h2>Anglais</h2><h3>Nom commun</h3><ol><li>Phare.</li></ol>", edition: "fr")
      I18n.with_locale(:fr) { expect(look_up("lighthouse").definitions.sole.html).to include("Phare.") }
    end

    it "asks the dictionaries of the server first" do
      build_stardict(dictionaries_root.join("a.ifo"), { "cat" => "Purrs" })
      DictionaryIndexJob.perform_now

      expect(look_up("cat").definitions.sole.source).to eq("Test dictionary")
    end

    it "says when it did not answer" do
      stub_request(:get, /wiktionary/).to_timeout
      expect(look_up("lighthouse")).to have_attributes(definitions: [], unavailable?: true)
    end

    it "is not unavailable when it has no entry" do
      stub_page("zzz", nil)
      expect(look_up("zzz")).to have_attributes(definitions: [], unavailable?: false)
    end

    it "asks once for a word" do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      request = stub_page("zzz", nil)
      2.times { look_up("zzz").definitions }
      expect(request).to have_been_requested.once
    end
  end
end
