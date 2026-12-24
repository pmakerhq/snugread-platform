require "rails_helper"

# == Schema Information
#
# Table name: annotations
#
#  id          :integer          not null, primary key
#  color       :string           default("yellow"), not null
#  locator     :json             not null
#  note        :text
#  share_token :string(22)
#  text        :text             not null
#  uuid        :string(36)
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  book_id     :integer          not null
#  user_id     :integer          not null
#
# Indexes
#
#  index_annotations_on_book_id                 (book_id)
#  index_annotations_on_share_token             (share_token) UNIQUE
#  index_annotations_on_user_id_and_book_id     (user_id,book_id)
#  index_annotations_on_user_id_and_updated_at  (user_id,updated_at)
#  index_annotations_on_user_id_and_uuid        (user_id,uuid) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id)
#
RSpec.describe Annotation do
  subject(:annotation) { build(:annotation) }

  it { is_expected.to belong_to(:user) }
  it { is_expected.to belong_to(:book) }
  it { is_expected.to validate_presence_of(:text) }
  it { is_expected.to validate_length_of(:note).is_at_most(10_000) }
  it { is_expected.to define_enum_for(:color).with_values(yellow: "yellow", green: "green", blue: "blue", pink: "pink").backed_by_column_of_type(:string).validating }

  it "is valid by default and defaults to yellow" do
    expect(annotation).to be_valid
    expect(described_class.new.color).to eq("yellow")
  end

  it "truncates a very long excerpt to 5,000 characters" do
    annotation.text = "a" * 6_000
    expect(annotation).to be_valid
    expect(annotation.text.length).to eq(5_000)
  end

  it "rejects a whitespace-only excerpt" do
    annotation.text = "   "
    expect(annotation).not_to be_valid
  end

  %w[ epub mobi azw3 ].each do |format|
    it "is allowed on #{format} books" do
      expect(build(:annotation, book: build(:book, format: format))).to be_valid
    end
  end

  %w[ pdf cbz cbr ].each do |format|
    it "is refused on #{format} books" do
      annotation.book = build(:book, format: format)
      expect(annotation).not_to be_valid
      expect(annotation.errors[:book]).to be_present
    end
  end

  describe "locator" do
    it "must be an object with a CFI range" do
      annotation.locator = "nope"
      expect(annotation).not_to be_valid

      annotation.locator = { "locations" => { "totalProgression" => 0.1 } }
      expect(annotation).not_to be_valid
      expect(annotation.errors.details[:locator]).to include(error: :missing_range)
    end

    it "needs no CFI when it gives the place inside a resource, as native clients do", :aggregate_failures do
      annotation.locator = { "href" => "OEBPS/ch1.xhtml", "locations" => { "progression" => 0.4, "cfi" => nil } }
      expect(annotation).to be_valid
      expect(annotation.cfi).to be_nil

      [ { "href" => "a.xhtml" }, { "href" => "a.xhtml", "locations" => "x" }, { "locations" => { "progression" => 0.4 } },
        { "href" => "a.xhtml", "locations" => { "progression" => 0.4, "cfi" => "/6/4" } } ].each do |locator|
        annotation.locator = locator
        expect(annotation).not_to be_valid
        expect(annotation.errors.details[:locator]).to include(error: :missing_range)
      end
    end

    it "holds the longest excerpt in any script, and is limited to 32 KB" do
      annotation.locator = annotation.locator.merge("text" => { "before" => "界" * 200, "highlight" => "界" * 5_000, "after" => "界" * 200 })
      expect(annotation).to be_valid

      annotation.locator = annotation.locator.merge("padding" => "x" * 33_000)
      expect(annotation).not_to be_valid
      expect(annotation.errors.details[:locator]).to include(error: :too_large)
    end
  end

  it "gets its whole quote from the text when a reader page older than 0004, kept on a device, cut it", :aggregate_failures do
    locator = annotation.locator.deep_merge("text" => { "highlight" => "é" * 1_000 })
    late = create(:annotation, text: "é" * 3_000, locator:)
    expect(late.locator).to eq(locator.deep_merge("text" => { "highlight" => "é" * 3_000 }))

    native = locator.merge("locations" => { "progression" => 0.4 })
    expect(create(:annotation, text: "é" * 3_000, locator: native).locator).to eq(native)
    without_text = locator.except("text")
    expect(create(:annotation, text: "the sea", locator: without_text).locator).to eq(without_text)
  end

  it "is destroyed with its user and its book" do
    created = create(:annotation)
    expect { created.book.destroy }.to change(described_class, :count).by(-1)
    created = create(:annotation)
    expect { created.user.destroy }.to change(described_class, :count).by(-1)
  end

  it "orders by position in the book" do
    late = create(:annotation, locator: build(:annotation).locator.deep_merge("locations" => { "totalProgression" => 0.8 }))
    early = create(:annotation, book: late.book, user: late.user)
    expect(described_class.in_reading_order).to eq([ early, late ])
  end
end
