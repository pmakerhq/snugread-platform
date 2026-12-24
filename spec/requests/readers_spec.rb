require "rails_helper"

RSpec.describe "Reader", :library_roots, type: :request do
  let(:library) { create(:library) }
  let(:root) { Pathname(library.path) }

  def add_book(path, format:, **attrs)
    create(:book, library: library, relative_path: path, format: format, status: "ready", title: "Emma", **attrs)
  end

  context "when signed out" do
    it "redirects to sign-in" do
      create(:user)
      get book_reader_path(add_book("emma.epub", format: "epub"))
      expect(response).to redirect_to(new_session_path)
    end
  end

  context "when signed in" do
    let(:user) { create(:user) }

    before { sign_in_as(user) }

    %w[ epub mobi azw3 ].each do |format|
      it "opens the reader for #{format}" do
        get book_reader_path(add_book("emma.#{format}", format: format))

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("data-controller=\"reader reader-toc dialog bookmarks-dialog reader-bookmark reading-progress reader-annotations reader-tools reader-listen reader-audiobook\"").and include("/books/")
        expect(response.body).to include("reader-").and include("turbo-cache-control")
        expect(response.headers["Content-Security-Policy"]).to include("script-src 'self'").and include("frame-src blob:").and include("connect-src 'self' blob:")
      end
    end

    it "lets the frames of the book show in Safari, use the book's style sheets, and nothing else frame the page" do
      get book_reader_path(add_book("emma.epub", format: "epub"))

      expect(response.headers["Content-Security-Policy"]).to match(/style-src 'self' 'unsafe-inline' blob:(;|$)/).and match(/frame-ancestors 'self'(;|$)/)
      expect(response.headers["Content-Security-Policy"]).to match(/script-src 'self'(;|$)/)
    end

    it "offers the dictionary only when there is one for the book, or when an admin allowed Wiktionary", :dictionaries do
      book = add_book("emma.epub", format: "epub")
      get book_reader_path(book)
      expect(response.body).not_to include("dictionary_panel")

      Setting.instance.update!(wiktionary_lookup: true)
      get book_reader_path(book)
      expect(response.body).to include("dictionary_panel").and include("look_up_action")
    end

    it "limits the search to the pages read, until the book is read" do
      book = add_book("emma.epub", format: "epub")
      get book_reader_path(book)
      expect(response.body).to include("Include pages I haven’t read")

      ReadStatus.create!(user:, book:, status: "read")
      get book_reader_path(book)
      expect(response.body).to include("search_panel")
      expect(response.body).not_to include("Include pages I haven’t read")
    end

    it "loads the reader bundle only on the reader page" do
      book = add_book("emma.epub", format: "epub")

      get book_reader_path(book)
      expect(response.body).to include("/assets/reader-")

      get book_path(book)
      expect(response.body).not_to include("/assets/reader-")
      expect(response.body).to include(book_reader_path(book))
    end

    it "links only the compiled stylesheet, never the Tailwind sources or the PDF viewer styles" do
      get book_reader_path(add_book("emma.epub", format: "epub"))

      expect(response.body).to include("/assets/application-")
      expect(response.body).not_to match(%r{/assets/(application\.tailwind|snugread/|pdf_reader)})
    end

    it "embeds the saved locator and shows the notice when it comes from another device" do
      book = add_book("emma.epub", format: "epub")
      progress = create(:reading_progress, user: user, book: book, device_name: "Pixel 8")

      get book_reader_path(book)

      expect(response.body).to include(CGI.escapeHTML(progress.locator.to_json)).and include("Continued from Pixel 8")
    end

    it "embeds nothing when there is no progress" do
      get book_reader_path(add_book("emma.epub", format: "epub"))
      expect(response.body).to include("data-reader-resume-value=\"{}\"").and(satisfy { |body| body.exclude?("Continued from") })
    end

    it "answers 404 for failed, missing and removed books" do
      [ { status: "failed" }, { status: "missing" }, { removed_at: Time.current } ].each do |attrs|
        get book_reader_path(add_book("x#{attrs.hash}.epub", format: "epub", **attrs))
        expect(response).to have_http_status(:not_found)
      end
    end

    it "opens the PDF reader with its own bundle and a worker-capable CSP" do
      book = add_book("emma.pdf", format: "pdf")

      get book_reader_path(book)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("data-controller=\"reader-pdf reader-toc dialog bookmarks-dialog reader-bookmark reading-progress reader-tools\"").and include("/assets/pdf_reader-").and include("/assets/pdf.worker.min-")
      expect(response.body).not_to include("/assets/reader-")
      expect(response.headers["Content-Security-Policy"]).to include("worker-src 'self' blob:").and include("script-src 'self'")
    end

    %w[ cbz cbr ].each do |format|
      it "opens the comic reader for #{format}" do
        book = add_book("emma.#{format}", format: format)
        get book_reader_path(book)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("data-controller=\"reader-comic bookmarks-dialog reader-bookmark reading-progress reader-tools\"").and include(book_pages_path(book)).and include("/assets/comic_reader-")
      end
    end

    it "opens at one of my highlights, ahead of the saved position, and not at another user's", :aggregate_failures do
      book = add_book("emma.epub", format: "epub")
      mine = create(:annotation, user: user, book: book)

      get book_reader_path(book, highlight: mine.id)
      expect(response.body).to include(ERB::Util.html_escape(mine.locator.to_json))

      get book_reader_path(book, highlight: create(:annotation, book: book).id)
      expect(response).to have_http_status(:not_found)
    end

    it "shows a Read button for a comic" do
      get book_path(add_book("emma.cbz", format: "cbz"))
      expect(response.body).to include("/reader")
    end
  end
end
