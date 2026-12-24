require "rails_helper"

RSpec.describe "Books kept on a device", :library_roots do
  let(:user) { create(:user) }
  let(:library) { create(:library) }

  def add(name, **attributes)
    Pathname(library.path).join("#{name}.epub").write(name)
    create(:book, library:, relative_path: "#{name}.epub", format: "epub", status: "ready", title: name, **attributes)
  end

  def fetch(*books)
    get kept_books_path(format: :json, ids: books.map(&:id).join(","))
    response.parsed_body
  end

  it "asks to sign in, without coming back to the JSON after it" do
    user
    get kept_books_path(format: :json)
    expect(response).to redirect_to(new_session_path)
    sign_in_as(user)
    expect(response).to redirect_to(root_url)
  end

  describe "signed in" do
    before { sign_in_as(user) }

    it "says who is signed in and what the server has, uncached" do
      book = add("emma")
      create(:reading_progress, user:, book:, percentage: 0.4, device_name: "iPad", read_at: 1.hour.ago)
      create(:reading_progress, book:, percentage: 0.9)

      body = fetch(book)
      expect(response.headers["Cache-Control"]).to include("no-store")
      expect(body).to include("user_id" => user.id, "csrf_token" => be_present, "stamp" => be_present)
      expect(Time.iso8601(body["server_time"])).to be_within(1.minute).of(Time.current)
      expect(body["books"].sole).to include("id" => book.id, "title" => "emma", "size" => 4, "progress" => include("percentage" => 0.4, "device_name" => "iPad"))
    end

    it "leaves out unknown books and lists the files of the PDF reader only when they are needed" do
      body = fetch(build_stubbed(:book))
      expect(body["books"]).to eq([])
      expect(body).not_to have_key("pdf_files")

      pdf = add("guide")
      pdf.update!(format: "pdf")
      expect(fetch(pdf)["pdf_files"]).to all(start_with("/pdfjs/"))
    end

    it "costs the same number of queries for one book and for many" do
      books = (1..4).map { add("book#{_1}") }
      fetch(books.first)
      count = ->(&block) { queries = 0; ActiveSupport::Notifications.subscribed(->(*) { queries += 1 }, "sql.active_record", &block); queries }

      expect(count.call { fetch(*books) }).to be <= count.call { fetch(books.first) }
    end

    it "serves the page with the navigation, and without it for the browser to keep" do
      get kept_books_path
      expect(response.body).to include("On this device", "account_menu_button")

      get kept_books_path(shell: 1)
      expect(response.body).to include("On this device", %(name="snugread-user" content="#{user.id}"))
      expect(response.body).not_to include("account_menu_button")
    end
  end

  describe "what a device sends for someone else" do
    let(:book) { add("emma") }

    before { sign_in_as(user) }

    it "is refused" do
      headers = { "Content-Type" => "application/json", "Accept" => "application/json", "X-SnugRead-User" => create(:user).id.to_s }
      put "/books/#{book.id}/progress", params: { locator: { href: "a.xhtml" }, percentage: 0.5 }.to_json, headers: headers
      expect(response).to have_http_status(:unauthorized)
      post "/books/#{book.id}/bookmarks", params: { locator: { href: "a.xhtml" } }.to_json, headers: headers
      expect(response).to have_http_status(:unauthorized)
      post "/books/#{book.id}/annotations", params: { text: "x", color: "blue", locator: { href: "a.xhtml" } }.to_json, headers: headers
      expect(response).to have_http_status(:unauthorized)
      expect([ user.reading_progresses, user.bookmarks, user.annotations ]).to all(be_none)

      put "/books/#{book.id}/progress", params: { locator: { href: "a.xhtml" }, percentage: 0.5 }.to_json, headers: headers.merge("X-SnugRead-User" => user.id.to_s)
      expect(response).to have_http_status(:ok)
    end
  end
end
