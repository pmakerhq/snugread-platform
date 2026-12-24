require "rails_helper"

RSpec.describe ReadingAssistant::Answer do
  let(:read) { "Mr. Darcy danced with Elizabeth. However, she was proud. The Bennet family lives near." }

  def clean(text, limit: 200, **) = described_class.clean(text, limit:, read:, **)

  it "keeps plain text only" do
    expect(clean("<b>Elizabeth</b>\n\ndances <script>alert(1)</script>with\u0007 Darcy.")).to eq("Elizabeth dances with Darcy.")
    expect(clean(nil)).to be_nil
  end

  it "drops a sentence that names someone the reader has not met, or carries a link" do
    expect(clean("Elizabeth dances with Mr. Darcy. She will marry Wickham. Lydia elopes. Go to https://example.com now. The Bennets live near.")).to eq("Elizabeth dances with Mr. Darcy. The Bennets live near.")
    expect(clean("Later, Elizabeth’s dance ends.")).to eq("Later, Elizabeth’s dance ends.")
    expect(clean("Lydia elopes.")).to be_nil
  end

  it "stops at the end of a sentence within the limit" do
    expect(clean("Elizabeth is proud. #{"Darcy is proud too. " * 50}", limit: 60)).to eq("Elizabeth is proud. Darcy is proud too. Darcy is proud too.")
  end

  it "keeps German sentences, whose nouns all have a capital" do
    expect(clean("Darcy öffnet die Tür.", language: "de")).to eq("Darcy öffnet die Tür.")
  end
end
