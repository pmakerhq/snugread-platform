require "rails_helper"

RSpec.describe "Book editing", :library_roots, type: :request do
  let(:admin) { create(:user, :admin) }
  let(:library) { create(:library) }
  let(:book) { create(:book, library: library, title: "Old", sort_title: "Old", status: "ready") }

  def update(params) = patch(book_path(book), params: { book: params })

  before { admin }

  context "when signed in as an admin" do
    before { sign_in_as(admin) }

    it "renders the form, also for a failed book" do
      book.update_columns(status: "failed")
      get edit_book_path(book)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Edit book", 'name="book[title]"', "Use cover from file")
    end

    it "saves, locks what changed and redirects to the book" do
      update(title: "New", publisher: "Press", authors_attributes: { "0" => { name: "Ann Writer", role: "author" }, "1" => { name: "Bob", role: "trl" } })

      expect(response).to redirect_to(book_path(book))
      expect(book.reload).to have_attributes(title: "New", publisher: "Press")
      expect(book.locked_fields).to contain_exactly("title", "publisher", "authors")
      expect(book.book_authors.map { [ _1.author.name, _1.role ] }).to eq([ %w[Ann\ Writer author], %w[Bob trl] ])
    end

    it "re-renders with inline errors and saves nothing on invalid input", :aggregate_failures do
      update(title: "New", isbn: "9780306406158")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("is not a valid ISBN", 'id="book_isbn_error"', 'aria-describedby="book_isbn_help book_isbn_error"')
      expect(book.reload.title).to eq("Old")
      expect(book.locked_fields).to be_empty
    end

    it "unlocks a field" do
      book.update!(locked_fields: [ "publisher" ], metadata_sources: { "publisher" => "user" })
      update(title: "Old", unlock: [ "publisher" ])
      expect(book.reload.locked_fields).to be_empty
    end

    it "enqueues BookOrganizeJob only for a layout field in a writable library", :aggregate_failures do
      expect { update(publisher: "Press") }.not_to have_enqueued_job(BookOrganizeJob)
      expect { update(title: "Other") }.to have_enqueued_job(BookOrganizeJob)
    end

    it "never organizes a read-only external library" do
      external = create(:book, library: create(:library, kind: :external, path: external_root.to_s), title: "A", sort_title: "A")
      expect { patch book_path(external), params: { book: { title: "B" } } }.not_to have_enqueued_job(BookOrganizeJob)
    end

    it "enqueues MetadataWriteBackJob for a writable format in a writable library only", :aggregate_failures do
      expect { update(title: "Other") }.to have_enqueued_job(MetadataWriteBackJob).with(book)

      external = create(:book, library: create(:library, kind: :external, path: external_root.to_s), title: "A", sort_title: "A")
      expect { patch book_path(external), params: { book: { title: "B" } } }.not_to have_enqueued_job(MetadataWriteBackJob)

      pdf = create(:book, library: library, format: "pdf", relative_path: "a.pdf", title: "A", sort_title: "A")
      expect { patch book_path(pdf), params: { book: { title: "B" } } }.to have_enqueued_job(MetadataWriteBackJob).with(pdf)

      mobi = create(:book, library: library, format: "mobi", relative_path: "a.mobi", title: "A", sort_title: "A")
      expect { patch book_path(mobi), params: { book: { title: "B" } } }.not_to have_enqueued_job(MetadataWriteBackJob)
    end

    it "does not enqueue a write-back when nothing was edited" do
      expect { update(title: "Old") }.not_to have_enqueued_job(MetadataWriteBackJob)
    end

    it "shows the file status line on the book page" do
      get book_path(book)
      expect(response.body).to include(%(id="file_status_book_#{book.id}"))

      get book_path(create(:book, library: library, format: "mobi", relative_path: "a.mobi", title: "P", sort_title: "P", status: "ready"))
      expect(response.body).to include("Changes are kept in SnugRead only for this format.")
    end

    it "says when changes stay in SnugRead, or are being saved into the file", :aggregate_failures do
      external = create(:book, library: create(:library, kind: :external, path: external_root.to_s), title: "A", sort_title: "A", status: "ready")
      get book_path(external)
      expect(response.body).to include("This library is read-only. Changes are kept in SnugRead only.")

      allow(MetadataWriteBackJob).to receive(:state).and_return("pending")
      get book_path(book)
      expect(response.body).to include("Saving to file")

      allow(MetadataWriteBackJob).to receive(:state).and_return(nil)
      FileBackup.create!(book: book, reason: "write_back", original_path: "/x/a.epub", backup_path: FileBackups.root.join("b.epub").to_s, checksum: "0" * 64, file_size: 1)
      get book_path(book)
      expect(response.body).to include("Metadata saved in the file on")
    end

    it "shows the lock and the unlock checkbox of a locked field" do
      book.update!(locked_fields: [ "title" ])
      get edit_book_path(book)
      expect(response.body).to include("Edited manually, protected from automatic updates", 'name="book[unlock][]"')
    end

    it "shows the edit action on the book page" do
      get book_path(book)
      expect(response.body).to include(edit_book_path(book))
    end
  end

  context "when signed in as a member" do
    before { sign_in_as(create(:user)) }

    it "is forbidden" do
      get edit_book_path(book)
      expect(response).to have_http_status(:forbidden)
      update(title: "New")
      expect(response).to have_http_status(:forbidden)
      expect(book.reload.title).to eq("Old")
    end

    it "does not show the edit action" do
      get book_path(book)
      expect(response.body).not_to include(edit_book_path(book))
    end
  end

  it "redirects anonymous visitors to sign-in" do
    get edit_book_path(book)
    expect(response).to redirect_to(new_session_path)
    update(title: "New")
    expect(response).to redirect_to(new_session_path)
  end
end
