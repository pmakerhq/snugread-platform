require "rails_helper"

RSpec.describe Books::Names do
  def names(text, language = "en") = described_class.new(Array(text), language:).call
  def listed(...) = names(...).select(&:listed).map(&:label)

  it "tells people from places, months, nations and the first word of a sentence" do
    text = "When Pierre left Moscow in June, Natásha said nothing. The French were near Moscow. However, Pierre asked Natásha again. " \
           "“Nothing,” answered Natásha. In Moscow, the French waited. The French sang. However, nobody in Moscow slept."
    expect(listed(text)).to eq(%w[ Natásha Pierre ])
  end

  it "gathers the ways one person is written, most used first" do
    text = "Miss Elizabeth Bennet smiled. “No,” said Elizabeth. Then Elizabeth Bennet left. He saw Elizabeth’s hat."
    name = names(text).first
    expect(name).to have_attributes(label: "Elizabeth", full: "Elizabeth Bennet", mentions: 4, shared: [])
    expect(name.spellings).to contain_exactly("Miss Elizabeth Bennet", "Elizabeth Bennet", "Elizabeth")
  end

  it "leaves out the author, named in a preface" do
    text = "Critics love Jane Austen. She wrote of Jane Bennet. Then Jane Bennet laughed. “Oh,” said Jane. Here Jane Austen smiles, and so does Jane."
    expect(described_class.new([ text ], language: "en", except: [ "Jane Austen" ]).call.first).to have_attributes(label: "Jane Bennet", full: nil)
  end

  it "never merges two people who share a name" do
    text = "Mr. Bennet read. Mrs. Bennet talked to Mr. Bennet. Jane Bennet listened, and so did Elizabeth Bennet. " \
           "Mrs. Bennet called Jane Bennet and Elizabeth Bennet. Then Bennet laughed, said Mr. Bennet."
    found = names(text)

    expect(found.map(&:label)).to contain_exactly("Mr. Bennet", "Mrs. Bennet", "Jane Bennet", "Elizabeth Bennet", "Bennet")
    expect(described_class.find(found, "Bennet")).to have_attributes(shared: contain_exactly("Mr. Bennet", "Mrs. Bennet", "Jane Bennet", "Elizabeth Bennet"), listed: false, mentions: 10)
    expect(described_class.find(found, "Mr Bennet").label).to eq("Mr. Bennet")
  end

  it "lists a family name mostly written alone once, for all who bear it" do
    text = "Homais parla. « Oui », dit Homais. Homais sortit avec Mme Homais. M. Homais rit, et Homais aussi."
    expect(listed(text, "fr")).to eq([ "Homais" ])
    expect(names(text, "fr").first.shared).to contain_exactly("M. Homais", "Mme Homais")
  end

  it "reads French titles, accents and elisions" do
    text = "Il parla à Mme Aubray. L’ami d’Élodie entra. « Non », dit Élodie. Qu’Élodie vienne ! M. de Villefort regarda Mme Aubray. " \
           "Mlle Danglars et M. de Villefort partirent pour Paris. Il aimait Paris. À Paris, Mlle Danglars chanta."
    expect(listed(text, "fr")).to contain_exactly("Élodie", "Mme Aubray", "M. Villefort", "Mlle Danglars")
  end

  it "does not take German nouns for people" do
    text = "Gregor öffnete die Tür. „Nein“, sagte Gregor. Die Schwester sah die Tür an. Herr Samsa kam. Der Vater rief Gregor, und Herr Samsa schloss die Tür."
    expect(listed(text, "de")).to eq([ "Gregor", "Herr Samsa" ])
  end

  it "works in other alphabets with capital letters, and finds nothing in those without" do
    expect(listed("Утром Анна вышла. Все ждали. Но Анна молчала, и тогда Иван ушёл. Больше Анна не видела, как Иван смеётся.", "ru")).to eq(%w[ Анна Иван ])
    expect(names("メロスは激怒した。必ず、かの邪智暴虐の王を除かなければならぬと決意した。", "ja")).to eq([])
  end

  it "marks the names of the last pages" do
    text = [ "He met Fernand. Then Fernand left. #{"some words go by here. " * 700}", "He met Mercédès. Then Mercédès left." ]
    expect(names(text, "fr").to_h { [ _1.label, _1.recent ] }).to eq("Fernand" => false, "Mercédès" => true)
  end

  it "cleans a selection" do
    { " “Elizabeth’s, " => "Elizabeth", "d’Artagnan" => "Artagnan", "Mr. Darcy." => "Mr. Darcy", "O’Brien" => "O’Brien", "…" => "" }.each do |selected, wanted|
      expect(described_class.clean(selected)).to eq(wanted)
    end
  end
end
