require "rails_helper"

RSpec.describe "Book pages", :library_roots, type: :request do
  let(:library) { create(:library) }
  let(:root) { Pathname(library.path) }
  let(:cache) { Pathname(Dir.mktmpdir("comics-cache")) }

  def add_book(path, format:)
    create(:book, library: library, relative_path: path, format: format, status: "ready", title: "Saga", checksum: SecureRandom.hex(32))
  end

  before { allow(Comics::Archive).to receive(:cache_root).and_return(cache) }
  after { FileUtils.rm_rf(cache) }

  it "redirects to sign-in when signed out" do
    create(:user)
    get book_pages_path(add_book("saga.cbz", format: "cbz"))
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    let(:cbz) do
      build_cbz(root.join("saga.cbz"))
      add_book("saga.cbz", format: "cbz")
    end

    before { sign_in_as(create(:user)) }

    it "lists the pages with their size, in order" do
      get book_pages_path(cbz)

      body = response.parsed_body
      expect(response).to have_http_status(:ok)
      expect(body["count"]).to eq(3)
      expect(body["pages"].first).to eq("number" => 1, "name" => "page1.png", "url" => book_page_path(cbz, 1), "width" => 20, "height" => 30)
      expect(body["pages"].pluck("number")).to eq([ 1, 2, 3 ])
    end

    it "serves a page inline with a sniffed type and long private caching" do
      get book_page_path(cbz, 2)

      expect(response).to have_http_status(:ok)
      expect(response.headers["Content-Type"]).to start_with("image/png")
      expect(response.headers["Content-Disposition"]).to start_with("inline")
      expect(response.headers["Cache-Control"]).to include("private").and include("max-age=31536000").and include("immutable")
      expect(response.headers["X-Content-Type-Options"]).to eq("nosniff")
      expect(response.body.b).to eq(comic_page(2))
    end

    it "answers 304 when the ETag matches" do
      get book_page_path(cbz, 1)
      get book_page_path(cbz, 1), headers: { "If-None-Match" => response.headers["ETag"] }

      expect(response).to have_http_status(:not_modified)
      expect(response.headers["Cache-Control"]).to include("immutable")
    end

    it "serves pages of a CBR and extracts it once" do
      build_cbr(root.join("saga.cbr"))
      book = add_book("saga.cbr", format: "cbr")

      get book_page_path(book, 3)
      expect(response.body.b).to eq(comic_page(3))
      expect(cache.join(book.checksum)).to be_directory

      allow(Open3).to receive(:popen3).and_call_original
      get book_page_path(book, 1)
      expect(response.body.b).to eq(comic_page(1))
      expect(Open3).not_to have_received(:popen3).with("bsdtar", "-xf", any_args)
    end

    it "returns 404 for out of range numbers, non-comics and removed books" do
      [ 0, 4, "x", -1 ].each do |number|
        get book_page_path(cbz, number)
        expect(response).to have_http_status(:not_found)
      end

      sample_books.epub(root.join("emma.epub"), title: "Emma", author: "Jane Austen")
      get book_pages_path(add_book("emma.epub", format: "epub"))
      expect(response).to have_http_status(:not_found)

      get book_pages_path(0)
      expect(response).to have_http_status(:not_found)

      cbz.update!(removed_at: Time.current)
      get book_pages_path(cbz)
      expect(response).to have_http_status(:not_found)
    end

    it "returns 404 when the file disappears between the path check and the read" do
      get book_pages_path(cbz) # names cached, as during reading
      allow(Zip::File).to receive(:open).and_raise(Errno::ENOENT)

      get book_page_path(cbz, 2)
      expect(response).to have_http_status(:not_found)
    end

    it "does not serve entries that are not images" do
      build_cbz(root.join("fake.cbz"), entries: { "page1.png" => "<svg xmlns='http://www.w3.org/2000/svg'/>", "page2.png" => comic_page(2) })
      book = add_book("fake.cbz", format: "cbz")

      get book_page_path(book, 1)
      expect(response).to have_http_status(:not_found)
    end

    it "explains an archive without images" do
      build_cbz(root.join("empty.cbz"), entries: { "readme.txt" => "hi" })

      get book_pages_path(add_book("empty.cbz", format: "cbz"))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body).to include("error" => "archive_no_images", "message" => "No images found in this archive")
    end

    it "explains an encrypted archive" do
      build_cbr(root.join("locked.cbr"), encrypted: true)

      get book_pages_path(add_book("locked.cbr", format: "cbr"))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["message"]).to eq("This archive is encrypted")
    end
  end
end
