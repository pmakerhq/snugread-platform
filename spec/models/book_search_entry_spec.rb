require "rails_helper"

RSpec.describe BookSearchEntry do
  let(:library) { create(:library) }

  def index(book, body: "", **meta)
    described_class.replace(book.id, { "title" => book.title, "authors" => nil, "series" => nil, "description" => nil, "subjects" => nil }.merge(meta.transform_keys(&:to_s)), body: body)
  end

  def search(text) = described_class.matching(Book.all, Search::Query.new(text).to_fts).to_a

  it "ranks a title match above a body-only match" do
    body_only = create(:book, library: library, title: "Other")
    titled = create(:book, library: library, title: "Whale")
    index(body_only, body: "the whale breached")
    index(titled)

    expect(search("whale").map(&:id)).to eq([ titled.id, body_only.id ])
  end

  it "ignores accents both ways" do
    book = create(:book, library: library, title: "Café Society")
    other = create(:book, library: library, title: "Resume")
    index(book)
    index(other, body: "un résumé")

    expect(search("cafe").map(&:id)).to eq([ book.id ])
    expect(search("résumé").map(&:id)).to eq([ other.id ])
  end

  it "returns a snippet with sentinels, escaped to <mark> only" do
    book = create(:book, library: library, title: "T")
    index(book, body: "intro <script>alert(1)</script> whale <b>end</b>")

    html = described_class.highlight(search("whale").first.snippet)

    expect(html).to include("<mark>whale</mark>").and include("&lt;script&gt;")
    expect(html).to include("&lt;b&gt;")
    expect(html).not_to include("<script>")
  end

  it "matches a prefix on the last term" do
    book = create(:book, library: library, title: "Leviathan")
    index(book)
    expect(search("levia").map(&:id)).to eq([ book.id ])
  end
end
