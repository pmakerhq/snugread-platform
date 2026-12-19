require "rails_helper"

RSpec.describe "Books::EpubDiagnoses", :library_roots do
  let(:library) { create(:library) }
  let(:path) { Pathname(library.path).join("emma.epub") }
  let(:book) { create(:book, library: library, relative_path: "emma.epub", status: "ready", language: "en") }

  let(:frame) { { "Turbo-Frame" => "epub_diagnosis_book_#{book.id}" } }

  before { sample_books.epub(path, title: "Emma", author: "Jane Austen", text: EpubDefects::CAFE) }

  context "when signed in as admin" do
    before { sign_in_as(create(:user, :admin)) }

    it "says when there is nothing wrong" do
      get book_epub_diagnosis_path(book), headers: frame

      expect(response.body).to include("No problems found").and include("epub_diagnosis_book_#{book.id}")
      expect(response.body).not_to include("Repair EPUB")
    end

    it "lists the issues in plain language with a repair button" do
      break_encoding(path)
      break_toc(path)
      remove_language(path)

      get book_epub_diagnosis_path(book), headers: frame

      expect(response.body).to include("1 chapter declares the wrong text encoding")
        .and include("4 table-of-contents links point nowhere")
        .and include('Repair will set it to &quot;en&quot;')
        .and include("Repair EPUB")
      expect(response.body).not_to include("disabled")
    end

    it "shows the diagnosis of a read-only library with the repair button disabled and explained" do
      external = create(:library, kind: :external, path: external_root.tap(&:mkpath).to_s)
      ext_path = Pathname(external.path).join("emma.epub")
      sample_books.epub(ext_path, title: "Emma", author: "Jane Austen")
      break_toc(ext_path)
      ext_book = create(:book, library: external, relative_path: "emma.epub", status: "ready")

      get book_epub_diagnosis_path(ext_book), headers: frame

      expect(response.body).to include("table-of-contents link").and include("This library is read-only")
      expect(response.body).to match(/<button[^>]*disabled[^>]*>/)
    end

    it "reports a file that is not an EPUB archive" do
      path.binwrite("junk")

      get book_epub_diagnosis_path(book), headers: frame

      expect(response.body).to include("could not be checked")
    end

    it "404s for a book that is not an EPUB" do
      pdf = create(:book, library: library, relative_path: "x.pdf", format: "pdf")
      get book_epub_diagnosis_path(pdf), headers: frame
      expect(response).to have_http_status(:not_found)
    end
  end

  it "404s for a member" do
    sign_in_as(create(:user))
    get book_epub_diagnosis_path(book), headers: frame
    expect(response).to have_http_status(:not_found)
  end

  it "redirects anonymous visitors to sign in" do
    create(:user)
    get book_epub_diagnosis_path(book), headers: frame
    expect(response).to redirect_to(new_session_path)
  end
end
