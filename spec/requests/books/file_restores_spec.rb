require "rails_helper"

RSpec.describe "Book history and file restore", :backup_root, :library_roots do
  let(:library) { create(:library) }
  let(:path) { Pathname(library.path).join("emma.epub") }
  let!(:book) do
    sample_books.epub(path, title: "Emma", author: "Jane Austen")
    create(:book, library:, relative_path: "emma.epub", title: "Emma", sort_title: "Emma", status: "ready",
                  checksum: Digest::SHA256.file(path).hexdigest, file_size: path.size, file_mtime: path.mtime)
  end
  let(:original) { path.binread }

  before do
    original
    sign_in_as(create(:user, :admin))
    patch book_path(book), params: { book: { title: "Emma, Revised" } }
    MetadataWriteBackJob.perform_now(book.reload)
  end

  it "lists what changed, from what, by whom, and offers the backup taken before the write" do
    backup = book.file_backups.sole
    expect(book.book_changes.find_by(field: "title")).to have_attributes(old_value: "Emma", new_value: "Emma, Revised", source: "user", file_backup: backup)

    get book_path(book)

    expect(response.body).to include("Change history", "edited by an admin", "Emma, Revised", book_file_restores_path(book, file_backup_id: backup.id))
  end

  it "restores the file, backs up the current one, unlocks the fields and reads the file again" do
    backup = book.file_backups.sole

    expect { post book_file_restores_path(book, file_backup_id: backup.id) }.to have_enqueued_job(BookAnalysisJob).with(book)

    expect(response).to redirect_to(book_path(book))
    expect(path.binread).to eq(original)
    expect(backup.reload.restored_at).to be_present
    expect(book.file_backups.where(reason: "restore").count).to eq(1)
    expect(book.reload.locked_fields).not_to include("title")
    expect(book.checksum).to eq(Digest::SHA256.hexdigest(original))
  end

  it "never touches a read-only library" do
    backup = book.file_backups.sole
    Library.where(id: library.id).update_all(kind: "external", writable: false)

    post book_file_restores_path(book, file_backup_id: backup.id)

    expect(flash[:alert]).to include("read-only")
    expect(backup.reload.restored_at).to be_nil
  end
end
