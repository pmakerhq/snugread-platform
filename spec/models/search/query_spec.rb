require "rails_helper"

RSpec.describe Search::Query do
  def fts(input) = described_class.new(input).to_fts

  it "quotes plain words and prefixes the last one" do
    expect(fts("moby dick")).to eq('"moby" "dick"*')
  end

  it "keeps a balanced quoted text as a phrase without prefix" do
    expect(fts('"call me ishmael"')).to eq('"call me ishmael"')
    expect(fts('white "call me ishmael"')).to eq('"white" "call me ishmael"')
  end

  it "treats an unbalanced quote as a separator" do
    expect(fts('"moby')).to eq('"moby"*')
    expect(fts('moby "dick" "')).to eq('"moby" "dick"')
  end

  it "never lets FTS5 operators through" do
    expect(fts("cats AND dogs OR NOT NEAR(a b) -x *")).to eq('"cats" "AND" "dogs" "OR" "NOT" "NEAR(a" "b)" "-x"*')
    expect(fts("(a OR b)*")).to eq('"(a" "OR" "b)*"*')
  end

  it "drops one-character terms unless the whole query is one character" do
    expect(fts("a moby")).to eq('"moby"*')
    expect(fts("a")).to eq('"a"*')
  end

  it "returns nil for input without words" do
    expect(fts("")).to be_nil
    expect(fts(nil)).to be_nil
    expect(fts('" * - ( ) ""')).to be_nil
  end

  it "never produces a syntax error in SQLite" do
    [ '"', "*", "-", "NEAR(", "a AND", "\"\"\"", "title:foo", "foo^", "{a b}", "\u0000", "é\"è" ].each do |input|
      expression = fts(input) or next
      expect { BookSearchEntry.connection.select_all("SELECT rowid FROM book_search_entries WHERE book_search_entries MATCH ?", "SQL", [ expression ]) }.not_to raise_error
    end
  end
end
