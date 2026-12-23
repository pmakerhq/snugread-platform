require "rails_helper"

# == Schema Information
#
# Table name: reading_lists
#
#  id                       :integer          not null, primary key
#  description              :text
#  name                     :string(100)      not null
#  reading_list_items_count :integer          default(0), not null
#  uuid                     :string(36)
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  user_id                  :integer          not null
#
# Indexes
#
#  index_reading_lists_on_user_id                 (user_id)
#  index_reading_lists_on_user_id_and_name        (user_id,name) UNIQUE
#  index_reading_lists_on_user_id_and_updated_at  (user_id,updated_at)
#  index_reading_lists_on_user_id_and_uuid        (user_id,uuid) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
RSpec.describe ReadingList do
  subject(:list) { create(:reading_list) }

  let(:books) { create_list(:book, 3, status: "ready") }

  it { is_expected.to belong_to(:user) }
  it { is_expected.to have_many(:books).through(:reading_list_items) }
  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_length_of(:name).is_at_most(100) }
  it { is_expected.to validate_uniqueness_of(:name).scoped_to(:user_id).case_insensitive }

  it "allows the same name for two users" do
    create(:reading_list, name: "Saga")
    expect(build(:reading_list, name: "saga")).to be_valid
  end

  def order = list.reload.reading_list_items.map { |item| [ item.book_id, item.position ] }

  describe "positions" do
    before { books.each { |book| list.add(book) } }

    it "appends at the end, contiguous from 1" do
      expect(order).to eq(books.each_with_index.map { |book, index| [ book.id, index + 1 ] })
      expect(list.reading_list_items_count).to eq(3)
    end

    it "keeps one row when a book is added twice" do
      list.add(books.first)
      expect(list.reading_list_items.count).to eq(3)
    end

    it "moves an item and keeps positions contiguous" do
      list.reading_list_items.find_by(book: books.last).update!(position: 1)
      expect(order).to eq([ [ books.last.id, 1 ], [ books[0].id, 2 ], [ books[1].id, 3 ] ])
    end

    it "clamps positions beyond the end and below 1" do
      list.reading_list_items.find_by(book: books.first).update!(position: 99)
      expect(order.last).to eq([ books.first.id, 3 ])
      list.reading_list_items.find_by(book: books.first).update!(position: 0)
      expect(order.first).to eq([ books.first.id, 1 ])
    end

    it "closes the gap on removal" do
      list.reading_list_items.find_by(book: books[1]).destroy
      expect(order).to eq([ [ books[0].id, 1 ], [ books[2].id, 2 ] ])
      expect(list.reload.reading_list_items_count).to eq(2)
    end
  end

  describe "#next_after" do
    before { books.each { |book| list.add(book) } }

    it "returns the following item" do
      expect(list.next_after(books[0]).book).to eq(books[1])
    end

    it "skips removed books" do
      books[1].update!(removed_at: Time.current)
      expect(list.next_after(books[0]).book).to eq(books[2])
    end

    it "returns nothing after the last item or for a book outside the list" do
      expect(list.next_after(books.last)).to be_nil
      expect(list.next_after(create(:book, status: "ready"))).to be_nil
    end
  end
end
