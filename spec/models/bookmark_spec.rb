require "rails_helper"

# == Schema Information
#
# Table name: bookmarks
#
#  id         :integer          not null, primary key
#  label      :string(200)
#  locator    :json             not null
#  uuid       :string(36)
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  book_id    :integer          not null
#  user_id    :integer          not null
#
# Indexes
#
#  index_bookmarks_on_book_id                             (book_id)
#  index_bookmarks_on_user_id_and_book_id_and_created_at  (user_id,book_id,created_at)
#  index_bookmarks_on_user_id_and_updated_at              (user_id,updated_at)
#  index_bookmarks_on_user_id_and_uuid                    (user_id,uuid) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id)
#
RSpec.describe Bookmark do
  subject(:bookmark) { build(:bookmark) }

  it { is_expected.to belong_to(:user) }
  it { is_expected.to belong_to(:book) }
  it { is_expected.to validate_length_of(:label).is_at_most(200) }

  it "is destroyed with its user and its book" do
    bookmark.save!
    expect { bookmark.user.destroy }.to change(described_class, :count).by(-1)
    other = create(:bookmark)
    expect { other.book.destroy }.to change(described_class, :count).by(-1)
  end

  describe "locator" do
    it "must be an object with an href or locations" do
      expect(build(:bookmark, locator: { "locations" => { "position" => 3 } })).to be_valid
      expect([ {}, "text", [ 1 ], nil, { "title" => "x" } ].map { |value| build(:bookmark, locator: value).valid? }).to all(be false)
    end

    it "is limited to 10 KB" do
      bookmark.locator = { "href" => "a.xhtml", "title" => "x" * 11.kilobytes }
      expect(bookmark).not_to be_valid
      expect(bookmark.errors[:locator]).to be_present
    end
  end

  describe "default label" do
    it "is the chapter title" do
      expect(create(:bookmark, label: nil).label).to eq("Chapter 1")
    end

    it "is the page for page-based books" do
      expect(create(:bookmark, label: "", locator: { "href" => "publication.pdf", "locations" => { "position" => 12, "totalProgression" => 0.4 } }).label).to eq("Page 12")
    end

    it "is the percentage without chapter or page" do
      expect(create(:bookmark, label: nil, locator: { "href" => "a.xhtml", "locations" => { "totalProgression" => 0.256, "cfi" => "epubcfi(/6/2)" } }).label).to eq("26%")
    end

    it "is in the language of the user, whatever the current locale" do
      user = create(:user, locale: "fr")
      locator = { "href" => "a.xhtml", "locations" => { "progression" => 0.5 } }
      expect(create(:bookmark, user: user, label: nil, locator: locator).label).to eq("Signet")
    end

    it "keeps a given label and restores the default when blanked" do
      bookmark = create(:bookmark, label: "  Best part ")
      expect(bookmark.label).to eq("Best part")
      bookmark.update!(label: " ")
      expect(bookmark.label).to eq("Chapter 1")
    end
  end

  describe ".in_reading_order" do
    it "sorts by position in the book, then by creation" do
      user = create(:user)
      book = create(:book)
      late = create(:bookmark, user: user, book: book, locator: { "href" => "a", "locations" => { "totalProgression" => 0.8 } })
      first = create(:bookmark, user: user, book: book, locator: { "href" => "a", "locations" => { "totalProgression" => 0.1 } })
      tie = create(:bookmark, user: user, book: book, locator: { "href" => "a", "locations" => { "totalProgression" => 0.1 } }, created_at: 1.day.from_now)

      expect(described_class.in_reading_order).to eq([ first, tie, late ])
    end
  end

  describe "#same_place?" do
    it "compares CFIs, else page positions" do
      epub = build(:bookmark)
      expect(epub.same_place?({ "locations" => { "cfi" => "epubcfi(/6/4!/4/2)" } })).to be true
      expect(epub.same_place?({ "locations" => { "cfi" => "epubcfi(/6/6)" } })).to be false

      pdf = build(:bookmark, locator: { "href" => "publication.pdf", "locations" => { "position" => 4 } })
      expect(pdf.same_place?({ "href" => "publication.pdf", "locations" => { "position" => 4 } })).to be true
      expect(pdf.same_place?({ "href" => "publication.pdf", "locations" => { "position" => 5 } })).to be false
      expect(pdf.same_place?({ "href" => "publication.pdf", "locations" => "4" })).to be false
    end
  end
end
