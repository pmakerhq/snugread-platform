require "rails_helper"

RSpec.describe Identification::IsbnText do
  # Checksum-valid ISBNs.
  own = "9782012101470"
  other = "9782207002308"
  third = "9791024701172"

  {
    "a labelled ISBN on the copyright page" => [ [ "Dépôt légal : mars 2005\nISBN 978-2-01-210147-0" ], own ],
    "an ISBN-10 after its label, as ISBN-13" => [ [ "ISBN: 0-14-143951-3" ], "9780141439518" ],
    "a lone bare ISBN-13" => [ [ "Imprimé en France 9782012101470" ], own ],
    "the copyright page, not the list of the same author's books" => [
      [ "Du même auteur\nISBN 978-2-207-00230-8\nISBN 979-10-247-0117-2\nISBN 978-2-84789-000-6", "© Hachette 2005\nISBN 978-2-01-210147-0" ], own
    ],
    "the ISBN closest to the legal notice" => [
      [ "Collection ISBN 978-2-207-00230-8#{' ' * 300}\nISBN 978-2-01-210147-0\nDépôt légal : 2005" ], own
    ],
    "a labelled ISBN over a bare one" => [ [ "Réf. 9782207002308", "ISBN 978-2-01-210147-0" ], own ]
  }.each do |description, (chunks, isbn)|
    it("finds #{description}") { expect(described_class.find(chunks)).to eq(isbn) }
  end

  {
    "an invalid checksum" => [ "ISBN 978-2-01-210147-1" ],
    "a bare ISBN-10 (could be any number)" => [ "Call 0141439513 now" ],
    "two different bare ISBNs" => [ "9782012101470 and 9782207002308" ],
    "two labelled ISBNs without legal notice" => [ "ISBN 978-2-01-210147-0", "ISBN 978-2-207-00230-8" ],
    "only a list of other books" => [ "ISBN #{own} ISBN #{other} ISBN #{third}" ],
    "no text" => []
  }.each do |description, chunks|
    it("finds nothing in #{description}") { expect(described_class.find(chunks)).to be_nil }
  end

  it "reads a series position hint" do
    expect([ "Astérix Tome 12", "ARIOL n°3", "vol. 7", "Rien" ].map { described_class.position(_1) }).to eq([ 12, 3, 7, nil ])
  end
end
