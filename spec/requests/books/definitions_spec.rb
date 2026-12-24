require "rails_helper"

RSpec.describe "Definitions", :dictionaries do
  let(:book) { create(:book, format: "epub", status: "ready", language: "en") }

  before do
    build_stardict(dictionaries_root.join("en/words.ifo"), { "study" => "To learn <things>" }, name: "Words")
    DictionaryIndexJob.perform_now
  end

  it "is for signed-in readers" do
    create(:user)
    get book_definitions_path(book, word: "study")
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in_as(create(:user)) }

    it "shows the entry of an inflected word and its dictionary" do
      get book_definitions_path(book, word: "Studies,")
      expect(response.body).to include("study</h3>", "To learn &lt;things&gt;", "Words")
    end

    it "says when there is no entry, or no word" do
      get book_definitions_path(book, word: "<b>zebra")
      expect(response.body).to include("No entry for “b&gt;zebra”")

      get book_definitions_path(book, word: "…")
      expect(response.body).to include("Type a word")
    end

    it "does not know books that cannot be opened" do
      book.update!(status: "missing")
      get book_definitions_path(book, word: "study")
      expect(response).to have_http_status(:not_found)
    end

    it "credits and links Wiktionary" do
      Setting.instance.update!(wiktionary_lookup: true)
      stub_request(:get, %r{\Ahttps://en\.wiktionary\.org/}).to_return(body: { query: { pages: [ { extract: "<h2>English</h2><h3>Noun</h3><ol><li>A tower</li></ol>" } ] } }.to_json)
      get book_definitions_path(book, word: "lighthouse")
      expect(response.body).to include("A tower", 'href="https://en.wiktionary.org/wiki/lighthouse"', "CC BY-SA 4.0")

      stub_request(:get, %r{\Ahttps://en\.wiktionary\.org/}).to_return(status: 503)
      get book_definitions_path(book, word: "beacon")
      expect(response.body).to include("Wiktionary did not answer")
    end
  end
end
