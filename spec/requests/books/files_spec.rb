require "rails_helper"

RSpec.describe "Book files", :library_roots, type: :request do
  let(:library) { create(:library) }
  let(:root) { Pathname(library.path) }
  let(:book) do
    sample_books.epub(root.join("emma.epub"), title: "Emma", author: "Jane Austen")
    create(:book, library: library, relative_path: "emma.epub", status: "ready")
  end

  it "redirects to sign-in when signed out" do
    create(:user)
    get book_file_path(book)
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in_as(create(:user)) }

    it "serves the file inline with the format's content type" do
      get book_file_path(book)

      expect(response).to have_http_status(:ok)
      expect(response.headers["Content-Type"]).to start_with("application/epub+zip")
      expect(response.headers["Content-Disposition"]).to start_with("inline")
      expect(response.headers["Accept-Ranges"]).to eq("bytes")
      expect(response.headers["X-Content-Type-Options"]).to eq("nosniff")
      expect(response.body.b).to eq(File.binread(book.absolute_path))
    end

    it "serves a byte range with 206" do
      get book_file_path(book), headers: { "Range" => "bytes=0-3" }

      expect(response).to have_http_status(:partial_content)
      expect(response.body.b).to eq("PK\x03\x04".b)
      expect(response.headers["Content-Range"]).to start_with("bytes 0-3/")
    end

    it "serves a PDF as application/pdf and answers Range with 206" do
      sample_books.pdf(root.join("guide.pdf"), title: "Guide")
      pdf = create(:book, library: library, relative_path: "guide.pdf", format: "pdf", status: "ready")

      get book_file_path(pdf), headers: { "Range" => "bytes=0-4" }

      expect(response).to have_http_status(:partial_content)
      expect(response.headers["Content-Type"]).to start_with("application/pdf")
      expect(response.body).to eq("%PDF-")
    end

    it "takes the content type from the book format, not the file name" do
      sample_books.mobi(root.join("kindle.azw3"), title: "Kindle")
      azw3 = create(:book, library: library, relative_path: "kindle.azw3", format: "azw3", status: "ready")

      get book_file_path(azw3)

      expect(response.headers["Content-Type"]).to start_with("application/vnd.amazon.ebook")
    end

    it "answers 404 when the file is gone" do
      FileUtils.rm(book.absolute_path)
      get book_file_path(book)
      expect(response).to have_http_status(:not_found)
    end

    it "answers 404 for a removed or failed book" do
      book.update!(removed_at: Time.current)
      get book_file_path(book)
      expect(response).to have_http_status(:not_found)

      book.update!(removed_at: nil, status: "failed")
      get book_file_path(book)
      expect(response).to have_http_status(:not_found)
    end

    it "answers 404 when the relative path escapes the library" do
      File.write(root.join("..", "secret.epub"), "TOPSECRETBYTES")
      evil = create(:book, library: library, relative_path: "../secret.epub", status: "ready")

      get book_file_path(evil)

      expect(response).to have_http_status(:not_found)
      expect(response.body).not_to include("TOPSECRETBYTES")
    end

    it "answers 404 when the file is a symlink leaving the library" do
      secret = Pathname(Dir.mktmpdir).join("secret.epub").tap { |file| file.write("TOPSECRETBYTES") }
      File.symlink(secret, root.join("link.epub"))
      linked = create(:book, library: library, relative_path: "link.epub", status: "ready")

      get book_file_path(linked)

      expect(response).to have_http_status(:not_found)
    end

    it "rejects a disabled user" do
      delete session_path
      user = create(:user, :disabled)
      post session_path, params: { email_address: user.email_address, password: AuthenticationHelpers::PASSWORD }
      get book_file_path(book)
      expect(response).to redirect_to(new_session_path)
    end
  end
end
