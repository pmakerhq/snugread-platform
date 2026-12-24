require "rails_helper"

RSpec.describe Books::Passages do
  def passages(text, *spellings) = described_class.new(text, described_class.pattern(spellings)).call

  it "gives whole sentences around a name, wherever the file wraps its lines" do
    text = "It rained. Nobody spoke for an hour, and the fire went out.\nThen Mr.\nDarcy came in. He sat down by the window and read a long letter from his sister, twice, " \
           "without a word to anyone in the room, which was noticed. Later it stopped raining."
    expect(passages(text, "Mr. Darcy")).to eq([ "Then Mr. Darcy came in. He sat down by the window and read a long letter from his sister, twice, without a word to anyone in the room, which was noticed." ])
  end

  it "puts mentions close to each other in one passage, and never repeats a sentence" do
    text = "Emma sat. Emma stood. #{"Rain fell on the roof all night long. " * 20}Emma slept."
    found = passages(text, "Emma")
    expect(found.size).to eq(2)
    expect(found.first).to start_with("Emma sat. Emma stood.")
    expect(found.last).to end_with("Emma slept.")
  end

  it "does not find a name inside another word" do
    expect(passages("Annabel saw Anna-Maria. Joanna waited.", "Ann")).to eq([])
  end

  it "finds a name in a script without spaces" do
    expect(passages("空が青い。彼はメロスを見た。風が吹く。", "メロス")).to eq([ "彼はメロスを見た。風が吹く。" ])
  end

  it "cuts a sentence without end between words" do
    passage = passages("#{"word " * 200}Emma#{" word" * 200}", "Emma").sole
    expect(passage).to match(/\A…word.*Emma.*word…\z/)
    expect(passage.length).to be < 600
  end
end
