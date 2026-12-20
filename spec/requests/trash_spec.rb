require "rails_helper"

RSpec.describe "Trash", :backup_root, :library_roots do
  let(:admin) { create(:user, :admin) }
  let(:member) { create(:user) }
  let(:library) { create(:library, name: "Managed") }
  let!(:emma) { add_book(title: "Emma", library: library) }

  def add_book(title:, library:, path: "#{title}.epub", checksum: nil)
    full = Pathname(library.path).join(path)
    full.dirname.mkpath
    full.write("content of #{title}")
    create(:book, library: library, relative_path: path, title: title, status: "ready", **{ checksum: }.compact)
  end

  describe "DELETE /books/:id" do
    it "moves the book to the trash" do
      sign_in_as(admin)

      delete book_path(emma)

      expect(response).to redirect_to(library_path(library.slug))
      expect(flash[:notice]).to eq("“Emma” moved to the trash")
      expect(emma.reload.removed_at).to be_present
      expect(Trash.entries.count).to eq(1)
    end

    it "refuses a read-only library and explains why" do
      external = create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s)
      walden = add_book(title: "Walden", library: external)
      sign_in_as(admin)

      get book_path(walden)
      expect(response.body).to include("Read-only library")

      delete book_path(walden)

      expect(response).to redirect_to(book_path(walden))
      expect(flash[:alert]).to include("read-only")
      expect(walden.reload.removed_at).to be_nil
    end

    it "is forbidden to members" do
      sign_in_as(member)

      delete book_path(emma)

      expect(response).to have_http_status(:forbidden)
      expect(emma.reload.removed_at).to be_nil
    end
  end

  describe "the trash page" do
    let!(:backup) { Trash.move!(emma, by: admin) }

    it "lists removed books with their size and who removed them" do
      sign_in_as(admin)

      get admin_trash_index_path

      expect(response.body).to include("Emma").and include("Emma.epub").and include(admin.email_address).and include("1 book")
    end

    it "restores a book" do
      sign_in_as(admin)

      post restore_admin_trash_path(backup)

      expect(response).to redirect_to(admin_trash_index_path)
      expect(emma.reload.removed_at).to be_nil
      expect(File.file?(emma.absolute_path)).to be true
    end

    it "deletes a book permanently" do
      sign_in_as(admin)

      delete admin_trash_path(backup)

      expect(Book.exists?(emma.id)).to be false
      expect(File.exist?(backup.backup_path)).to be false
    end

    it "is hidden from members" do
      sign_in_as(member)

      get admin_trash_index_path
      expect(response).to have_http_status(:not_found)

      post restore_admin_trash_path(backup)
      expect(emma.reload.removed_at).to be_present
    end
  end

  describe "PATCH /duplicates/:id/keep_only" do # rubocop:disable RSpec/MultipleMemoizedHelpers
    let(:external) { create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s) }
    let!(:copy) { add_book(title: "Emma", library: library, path: "copy/Emma.epub", checksum: emma.checksum) }
    let!(:outside) { add_book(title: "Emma", library: external, checksum: emma.checksum) }
    let!(:group) { DuplicateGroup.create!(kind: :same_file, match_key: emma.checksum) }

    it "keeps one book and moves the writable others to the trash" do
      sign_in_as(admin)

      patch keep_only_duplicate_group_path(group), params: { keep_book_id: emma.id }

      expect(flash[:notice]).to eq("Keeping Emma, 1 copy moved to the trash. 1 copy in a read-only library stayed in place.")
      expect(group.reload).to have_attributes(resolution: "kept", kept_book: emma)
      expect(copy.reload.removed_at).to be_present
      expect(outside.reload.removed_at).to be_nil
      expect(emma.reload.removed_at).to be_nil
    end

    it "lists what goes to the trash in the confirmation" do
      sign_in_as(admin)

      get duplicate_group_path(group)

      expect(response.body).to include("Keep only this one").and include("copy/Emma.epub").and include("stays in place")
    end

    it "rejects a book outside the group" do
      sign_in_as(admin)

      patch keep_only_duplicate_group_path(group), params: { keep_book_id: create(:book).id }

      expect(response).to have_http_status(:unprocessable_content)
      expect(copy.reload.removed_at).to be_nil
    end
  end
end
