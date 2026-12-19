require "rails_helper"

RSpec.describe "Duplicate groups", :library_roots do
  let(:library) { create(:library) }
  let!(:first) { create(:book, library: library, title: "Emma", checksum: "a" * 64, relative_path: "emma-one.epub") }
  let!(:second) { create(:book, library: library, title: "Emma", checksum: "a" * 64, relative_path: "emma-two.epub") }
  let!(:group) { DuplicateGroup.create!(kind: :same_file, match_key: "a" * 64) }

  context "when signed in as admin" do
    let(:admin) { create(:user, :admin) }

    before { sign_in_as(admin) }

    it "lists open groups with their members" do
      get duplicate_groups_path

      expect(response.body).to include("Same file").and include("emma-one.epub").and include("emma-two.epub")
    end

    it "shows the resolved tab and the empty state" do
      get duplicate_groups_path(tab: "resolved")

      expect(response.body).to include("Nothing resolved yet")
    end

    it "shows a group" do
      get duplicate_group_path(group)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("emma-one.epub")
    end

    it "keeps a member and marks the other as duplicate" do
      patch keep_duplicate_group_path(group), params: { book_id: first.id }

      expect(response).to redirect_to(duplicate_groups_path)
      expect(group.reload).to have_attributes(resolution: "kept", kept_book: first, resolved_by: admin)
      expect(second.kept_duplicate).to eq(first)
      expect(first.kept_duplicate).to be_nil
    end

    it "answers a Turbo Stream that removes the group" do
      patch keep_duplicate_group_path(group), params: { book_id: first.id }, as: :turbo_stream

      expect(response.body).to include(%(action="remove" target="#{ActionView::RecordIdentifier.dom_id(group)}"))
    end

    it "rejects a book outside the group with 422" do
      other = create(:book, library: library)

      patch keep_duplicate_group_path(group), params: { book_id: other.id }

      expect(response).to have_http_status(:unprocessable_content)
      expect(group.reload).to be_resolution_open
    end

    it "ignores then reopens a group" do
      patch ignore_duplicate_group_path(group)
      expect(group.reload).to be_resolution_ignored

      get duplicate_groups_path(tab: "resolved")
      expect(response.body).to include("emma-one.epub")

      patch reopen_duplicate_group_path(group)
      expect(group.reload).to be_resolution_open
    end

    it "never modifies books or files" do
      expect { patch keep_duplicate_group_path(group), params: { book_id: first.id } }
        .not_to change { Book.order(:id).pluck(:updated_at, :relative_path, :removed_at) }
    end
  end

  context "when signed in as a member" do
    before { sign_in_as(create(:user)) }

    it "answers 403 on every route" do
      get duplicate_groups_path
      expect(response).to have_http_status(:forbidden)
      get duplicate_group_path(group)
      expect(response).to have_http_status(:forbidden)
      patch keep_duplicate_group_path(group), params: { book_id: first.id }
      expect(response).to have_http_status(:forbidden)
      patch ignore_duplicate_group_path(group)
      expect(response).to have_http_status(:forbidden)
      patch reopen_duplicate_group_path(group)
      expect(response).to have_http_status(:forbidden)
      expect(group.reload).to be_resolution_open
    end
  end
end
