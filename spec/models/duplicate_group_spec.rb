require "rails_helper"

# == Schema Information
#
# Table name: duplicate_groups
#
#  id             :integer          not null, primary key
#  kind           :integer          not null
#  match_key      :string           not null
#  resolution     :integer          default("open"), not null
#  resolved_at    :datetime
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  kept_book_id   :integer
#  resolved_by_id :integer
#
# Indexes
#
#  index_duplicate_groups_on_kept_book_id        (kept_book_id)
#  index_duplicate_groups_on_kind_and_match_key  (kind,match_key) UNIQUE
#  index_duplicate_groups_on_resolution          (resolution)
#  index_duplicate_groups_on_resolved_by_id      (resolved_by_id)
#
# Foreign Keys
#
#  kept_book_id    (kept_book_id => books.id) ON DELETE => nullify
#  resolved_by_id  (resolved_by_id => users.id) ON DELETE => nullify
#
RSpec.describe DuplicateGroup, :library_roots do
  let(:library) { create(:library) }

  describe "enums" do
    it "defines kind and resolution" do
      expect(described_class.kinds).to eq("same_file" => 0, "same_book" => 1)
      expect(described_class.resolutions).to eq("open" => 0, "kept" => 1, "ignored" => 2)
    end
  end

  describe "#books" do
    it "returns the browsable books sharing the key, whatever the library" do
      a = create(:book, library: library, checksum: "c" * 64)
      b = create(:book, library: create(:library), checksum: "c" * 64)
      create(:book, library: library, checksum: "c" * 64, removed_at: Time.current)
      create(:book, library: library)

      group = described_class.create!(kind: :same_file, match_key: "c" * 64)
      expect(group.books).to contain_exactly(a, b)
    end

    it "matches ISBN and title keys" do
      a = create(:book, library: library, isbn: "9780141439518", title: "Emma Book")
      b = create(:book, library: library, isbn: "9780141439518", title: "Emma Book")

      expect(described_class.create!(kind: :same_book, match_key: "isbn:9780141439518").books).to contain_exactly(a, b)
      expect(described_class.create!(kind: :same_book, match_key: "emma book||").books).to contain_exactly(a, b)
    end
  end

  describe ".prune!" do
    it "destroys groups below two live members and keeps the others" do
      create(:book, library: library, checksum: "a" * 64)
      create(:book, library: library, checksum: "b" * 64)
      create(:book, library: library, checksum: "b" * 64)
      lone = described_class.create!(kind: :same_file, match_key: "a" * 64)
      pair = described_class.create!(kind: :same_file, match_key: "b" * 64)

      described_class.prune!

      expect(described_class.all).to contain_exactly(pair)
      expect { lone.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "destroys a group whose members are all removed" do
      create_list(:book, 2, library: library, checksum: "a" * 64, removed_at: Time.current)
      described_class.create!(kind: :same_file, match_key: "a" * 64)

      expect { described_class.prune! }.to change(described_class, :count).by(-1)
    end
  end

  describe "#refresh!" do
    it "reopens a kept group when the kept book is removed" do
      keeper, other = create_list(:book, 2, library: library, checksum: "a" * 64)
      third = create(:book, library: library, checksum: "a" * 64)
      group = described_class.create!(kind: :same_file, match_key: "a" * 64)
      group.keep!(keeper, create(:user, :admin))
      keeper.update!(removed_at: Time.current)

      group.refresh!

      expect(group.reload).to be_resolution_open
      expect(group.kept_book).to be_nil
      expect(group.books).to contain_exactly(other, third)
    end
  end
end
