require "rails_helper"

RSpec.describe "Browse", :library_roots, type: :request do
  let(:user) { create(:user) }
  let(:library) { create(:library, name: "Novels") }

  def add_book(title, status: "ready", author: nil, series: nil, position: nil, **attrs)
    create(:book, library: library, title: title, sort_title: title.downcase, status: status, series: series, series_position: position, **attrs).tap do |book|
      book.book_authors.create!(author: author, position: 0) if author
    end
  end

  context "when signed out" do
    before { user }

    it "redirects every browse page to sign-in" do
      book = add_book("Emma")
      [ libraries_path, library_path(library.slug), series_index_path, authors_path, book_path(book), download_book_path(book) ].each do |path|
        get path
        expect(response).to redirect_to(new_session_path)
      end
    end
  end

  context "when signed in" do
    before { sign_in_as(user) }

    describe "root and libraries" do
      it "redirects to the only library" do
        library
        get root_path
        expect(response).to redirect_to(library_path("novels"))
      end

      it "lists libraries when there are several" do
        library
        create(:library, name: "Comics")
        get root_path
        expect(response.body).to include("Novels").and include("Comics")
      end

      it "shows an empty state without library" do
        get root_path
        expect(response.body).to include("No library yet")
      end
    end

    describe "library page" do
      it "lists ready, pending and failed books, each non-ready one with its status pill" do
        add_book("Emma")
        add_book("Pending Book", status: "pending")
        failed = add_book("Failed Book", status: "failed")
        add_book("Missing Book", status: "missing")
        add_book("Removed Book", removed_at: Time.current)

        get library_path(library.slug)

        expect(response.body).to include("Emma").and include("Pending Book").and include("Queued")
        expect(response.body).to include("Failed Book").and include("Failed").and include(book_path(failed))
        expect(response.body).not_to include("Missing Book", "Removed Book")
      end

      it "leaves failed books out of a read status filter" do
        add_book("Failed Book", status: "failed")
        get library_path(library.slug, status: "none")
        expect(response.body).not_to include("Failed Book")
      end

      it "sorts by the whitelisted key and ignores unknown ones" do
        add_book("Beta", created_at: 2.days.ago)
        add_book("Alpha", created_at: 1.day.ago)
        get library_path(library.slug, sort: "added")
        expect(response.body.index("Alpha")).to be < response.body.index("Beta")

        get library_path(library.slug, sort: "1; DROP TABLE books")
        expect(response).to have_http_status(:ok)
      end

      it "paginates by 48 and keeps the sort" do
        create_list(:book, 50, library: library, status: "ready", title: "Some book")

        get library_path(library.slug, sort: "added")
        expect(response.body.scan("sr-book__title").size).to eq(48)
        expect(response.body).to include("sort=added").and include("page=2")

        get library_path(library.slug, sort: "added", page: 2)
        expect(response.body.scan("sr-book__title").size).to eq(2)
      end

      it "sends a page past the end to the last page, keeping the other params" do
        create_list(:book, 50, library: library, status: "ready", title: "Some book")

        get library_path(library.slug, sort: "added", page: 99)
        expect(response).to redirect_to(library_path(library.slug, sort: "added", page: 2))

        get books_path(sort: "title", direction: "desc", page: 7)
        expect(response).to redirect_to(books_path(sort: "title", direction: "desc", page: 2))
      end

      it "shows the empty state, with a rescan button for admins only" do
        get library_path(library.slug)
        expect(response.body).to include("No books yet")
        expect(response.body).not_to include("Rescan now")

        sign_in_as(create(:user, :admin))
        get library_path(library.slug)
        expect(response.body).to include("Rescan now")
      end

      it "runs a bounded number of queries for 50 books with covers and authors" do
        author = Author.for_name("Jane Austen")
        series = Series.create!(name: "Cycle")
        50.times { |i| add_book("Book #{i}", author: author, series: series, position: i) }
        small = queries_for { get library_path(library.slug) }

        5.times { |i| add_book("More #{i}", author: author, series: series, position: 100 + i) }
        expect(queries_for { get library_path(library.slug) }).to eq(small)
      end

      it "returns 404 for an unknown slug" do
        get library_path("nope")
        expect(response).to have_http_status(:not_found)
      end
    end

    describe "series" do
      let(:series) { Series.create!(name: "Les Rougon") }

      it "lists series that have browsable books, alphabetically" do
        add_book("One", series: series, position: 1)
        other = Series.create!(name: "Alpha Cycle")
        add_book("Two", series: other, position: 1)
        hidden = Series.create!(name: "Hidden Cycle")
        add_book("Three", series: hidden, status: "failed")

        get series_index_path

        expect(response.body).to include("Les Rougon").and include("Alpha Cycle")
        expect(response.body).not_to include("Hidden Cycle")
        expect(response.body.index("Alpha Cycle")).to be < response.body.index("Les Rougon")
      end

      it "paginates the volumes by 48, keeping the status filter" do
        (1..50).each { |i| add_book("Vol #{i}", series: series, position: i) }

        get series_path(series)
        expect(response.body.scan("sr-book__title").size).to eq(48)
        expect(response.body).to include("50 books").and include("page=2")

        get series_path(series, status: "none", page: 2)
        expect(response.body.scan("sr-book__title").size).to eq(2)

        get series_path(series, page: 5)
        expect(response).to redirect_to(series_path(series, page: 2))
      end

      it "orders volumes with fractional positions and unnumbered last" do
        add_book("Zeta", series: series)
        add_book("Second", series: series, position: 2)
        add_book("Half", series: series, position: 1.5)
        add_book("First", series: series, position: 1)

        get series_path(series)

        titles = response.body.scan(/class="sr-book__title" title="([^"]+)"/).flatten
        expect(titles).to eq(%w[First Half Second Zeta])
      end

      it "returns 404 when no volume is browsable or the series is unknown" do
        add_book("Gone", series: series, status: "missing")
        get series_path(series)
        expect(response).to have_http_status(:not_found)
        get series_path(0)
        expect(response).to have_http_status(:not_found)
      end

      it "shows the library on each card when the series spans libraries" do
        add_book("One", series: series, position: 1)
        other = create(:library, name: "Comics")
        create(:book, library: other, title: "Two", sort_title: "two", status: "ready", series: series, series_position: 2)

        get series_path(series)

        expect(response.body).to include("Comics").and include("Novels")
      end
    end

    describe "authors" do
      let(:author) { Author.for_name("Emile Zola") }

      it "lists authors with book counts" do
        add_book("A", author: author)
        add_book("B", author: author)
        add_book("Bad", author: Author.for_name("Nobody"), status: "failed")

        get authors_path

        expect(response.body).to include("Emile Zola").and include("2 books")
        expect(response.body).not_to include("Nobody")
      end

      it "paginates the books by 48, keeping the status filter, and sends a page past the end to the last page" do
        create_list(:book, 50, library: library, status: "ready", title: "Some book").each { |book| book.book_authors.create!(author: author, position: 0) }

        get author_path(author)
        expect(response.body.scan("sr-book__title").size).to eq(48)
        expect(response.body).to include("50 books").and include("page=2")

        get author_path(author, status: "none", page: 2)
        expect(response.body.scan("sr-book__title").size).to eq(2)

        get author_path(author, status: "none", page: 9)
        expect(response).to redirect_to(author_path(author, status: "none", page: 2))
      end

      it "keeps series groups in order across pages" do
        first = Series.create!(name: "Alpha")
        (1..48).each { |i| add_book("A#{i}", author: author, series: first, position: i) }
        add_book("Alone", author: author)

        get author_path(author, page: 2)
        expect(response.body).to include("Alone")
        expect(response.body).not_to include(">A1<")
      end

      it "groups books by series in volume order, then standalone books" do
        series = Series.create!(name: "Rougon")
        add_book("Vol 2", author: author, series: series, position: 2)
        add_book("Vol 1", author: author, series: series, position: 1)
        add_book("Alone B", author: author)
        add_book("Alone A", author: author)

        get author_path(author)

        body = response.body
        expect(body.index("Rougon")).to be < body.index("Vol 1")
        expect(body.index("Vol 1")).to be < body.index("Vol 2")
        expect(body.index("Vol 2")).to be < body.index("Alone A")
        expect(body.index("Alone A")).to be < body.index("Alone B")
      end

      it "returns 404 when the author has no browsable book" do
        add_book("Bad", author: author, status: "failed")
        get author_path(author)
        expect(response).to have_http_status(:not_found)
      end
    end

    describe "book page" do
      it "offers to continue reading with the saved percentage, only for the current user" do
        book = add_book("Emma", relative_path: "emma.epub")
        create(:reading_progress, book: book, percentage: 0.9)
        get book_path(book)
        expect(response.body).not_to include("Continue reading")

        create(:reading_progress, user: user, book: book, percentage: 0.424)
        get book_path(book)
        expect(response.body).to include("Continue reading (42%)").and include('aria-valuenow="42"')
      end

      it "shows the metadata, hides empty fields and links authors and series" do
        series = Series.create!(name: "Rougon")
        book = add_book("La Faute", author: Author.for_name("Emile Zola"), series: series, position: 5,
                        publisher: "Charpentier", isbn: "9781234567897", description: "A priest and a garden.", relative_path: "zola/faute.epub")
        book.tags << Tag.for_name("Naturalism")

        get book_path(book)

        expect(response.body).to include("La Faute").and include("Emile Zola").and include("Rougon").and include("book 5")
          .and include("Charpentier").and include("9781234567897").and include("A priest and a garden.").and include("Naturalism")
          .and include("zola/faute.epub").and include(download_book_path(book)).and include(author_path(Author.last))
        expect(response.body).not_to include("Pages")
      end

      it "shows a failed book with its Failed pill, without Read, and keeps the reason for admins" do
        book = add_book("Bad", status: "failed", error_message: "extractors.errors.invalid_package")

        get book_path(book)
        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Failed")
        expect(response.body).not_to include(book_reader_path(book), "Open problem files")

        sign_in_as(create(:user, :admin))
        get book_path(book)
        expect(response.body).to include("Open problem files").and include("The EPUB package document is missing or invalid.")
      end

      it "returns 404 for a missing book" do
        get book_path(add_book("Gone", status: "missing"))
        expect(response).to have_http_status(:not_found)
      end

      it "renders the cover with the title as alt text" do
        book = add_book("Emma")
        attach_cover(book)
        get book_path(book)
        expect(response.body).to include('alt="Emma"').and include("srcset")
      end
    end

    describe "related books" do
      it "returns other volumes of the series in a frame" do
        series = Series.create!(name: "Rougon")
        book = add_book("Vol 1", series: series, position: 1)
        add_book("Vol 2", series: series, position: 2)

        get related_book_path(book, kind: "series"), headers: { "Turbo-Frame" => "related_series" }

        expect(response.body).to include('id="related_series"').and include("Vol 2").and include("More in this series")
        expect(response.body).not_to include(">Vol 1<")
      end

      it "returns other books by the first author" do
        author = Author.for_name("Emile Zola")
        book = add_book("A", author: author)
        add_book("B", author: author)

        get related_book_path(book, kind: "author"), headers: { "Turbo-Frame" => "related_author" }

        expect(response.body).to include("More by Emile Zola").and include(">B<")
      end

      it "rejects unknown kinds" do
        get related_book_path(add_book("A"), kind: "bogus")
        expect(response).to have_http_status(:bad_request)
      end
    end

    describe "download" do
      let(:root) { Pathname(library.path) }

      it "sends the original file with its name and content type" do
        File.write(root.join("emma.epub"), "epub bytes")
        book = add_book("Emma", relative_path: "emma.epub")

        get download_book_path(book)

        expect(response).to have_http_status(:ok)
        expect(response.body).to eq("epub bytes")
        expect(response.headers["Content-Type"]).to start_with("application/epub+zip")
        expect(response.headers["Content-Disposition"]).to include("attachment").and include("emma.epub")
      end

      it "refuses a relative path escaping the library" do
        File.write(root.join("..", "secret.txt"), "TOPSECRETBYTES")
        book = add_book("Evil", relative_path: "../secret.txt")

        get download_book_path(book)

        expect(response).to have_http_status(:not_found)
        expect(response.body).not_to include("TOPSECRETBYTES")
      end

      it "answers 404 with a message when the file disappeared, without touching the book" do
        book = add_book("Gone", relative_path: "gone.epub")

        get download_book_path(book)

        expect(response).to have_http_status(:not_found)
        expect(response.body).to include("no longer on disk")
        expect(book.reload.status).to eq("ready")
      end
    end
  end

  def queries_for(&)
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
    count
  end
end
