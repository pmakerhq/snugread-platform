require "rails_helper"

# == Schema Information
#
# Table name: collections
#
#  id                     :integer          not null, primary key
#  collection_books_count :integer          default(0), not null
#  description            :text
#  name                   :string(100)      not null
#  uuid                   :string(36)
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  user_id                :integer          not null
#
# Indexes
#
#  index_collections_on_user_id                 (user_id)
#  index_collections_on_user_id_and_name        (user_id,name) UNIQUE
#  index_collections_on_user_id_and_updated_at  (user_id,updated_at)
#  index_collections_on_user_id_and_uuid        (user_id,uuid) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
RSpec.describe Collection do
  subject(:collection) { create(:collection) }

  it { is_expected.to belong_to(:user) }
  it { is_expected.to have_many(:books).through(:collection_books) }
  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_length_of(:name).is_at_most(100) }
  it { is_expected.to validate_uniqueness_of(:name).scoped_to(:user_id).case_insensitive }

  it "rejects a blank or whitespace-only name" do
    expect(build(:collection, name: "   ")).not_to be_valid
  end

  it "strips the name" do
    expect(create(:collection, name: "  Favorites ").name).to eq("Favorites")
  end

  it "rejects the same name in another case for one user" do
    user = create(:user)
    create(:collection, user: user, name: "Favorites")
    expect(build(:collection, user: user, name: "favorites")).not_to be_valid
  end

  it "allows the same name for two users" do
    create(:collection, name: "Favorites")
    expect(build(:collection, name: "Favorites")).to be_valid
  end

  it "gives its books in the order they were added" do
    books = create_list(:book, 3).reverse
    books.each { collection.add(_1) }
    # Read from the index on the books alone, which has another order: the one asked of the database is what counts.
    expect(collection.collection_books.pluck(:book_id)).to eq(books.map(&:id))
  end

  describe "#add" do
    let(:book) { create(:book, status: "ready") }

    it "keeps one row and counts it once when a book is added twice" do
      2.times { collection.add(book) }
      expect(collection.collection_books.count).to eq(1)
      expect(collection.reload.collection_books_count).to eq(1)
    end
  end

  it "deletes its rows but not its books" do
    book = create(:book, status: "ready")
    collection.add(book)
    expect { collection.destroy }.to change(CollectionBook, :count).by(-1)
    expect(Book.exists?(book.id)).to be(true)
  end

  it "is destroyed with its user" do
    collection
    expect { collection.user.destroy }.to change(described_class, :count).by(-1)
  end

  describe "#browsable_books" do
    it "hides removed books, keeping their row" do
      kept = create(:book, status: "ready")
      removed = create(:book, status: "ready", removed_at: Time.current)
      [ kept, removed ].each { |book| collection.add(book) }
      expect(collection.browsable_books).to contain_exactly(kept)
      expect(collection.collection_books.count).to eq(2)
    end
  end
end
