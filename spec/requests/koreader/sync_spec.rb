require "rails_helper"

# Replays what the kosync plugin of KOReader v2026.07.1 sends (docs/decisions/0005-koreader-sync.md).
RSpec.describe "KOReader sync protocol", :library_roots do
  let(:user) { create(:user, email_address: "nina@example.com") }
  let(:password) { KoreaderCredential.generate(user) }
  let(:headers) { sign_in_headers("nina@example.com", password) }
  let(:library) { create(:library) }

  def sign_in_headers(username, password)
    { "accept" => "application/vnd.koreader.v1+json", "user-agent" => "lua-Spore", "x-auth-user" => username, "x-auth-key" => OpenSSL::Digest::MD5.hexdigest(password) }
  end

  def push(document, headers: self.headers, **position)
    body = { document:, progress: "12", percentage: 0.3281, device: "Kitchen", device_id: "3E8D0F3C5C2F4B0E8F3A", **position }
    put "/koreader/syncs/progress", params: body.to_json, headers: headers.merge("content-type" => "application/json")
  end

  def pull(document, headers: self.headers) = get("/koreader/syncs/progress/#{document}", headers:)

  def expect_error(status, code)
    expect(response).to have_http_status(status)
    expect(response.media_type).to eq("application/json")
    expect(response.parsed_body).to match("code" => code, "message" => be_present)
  end

  describe "Login" do
    it "accepts the KOReader password" do
      get "/koreader/users/auth", headers: headers
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/json")
      expect(response.parsed_body).to eq("authorized" => "OK")
      expect(KoreaderCredential.sole.last_used_at).to be_present
    end

    it "refuses the account password, no headers, a revoked password and a disabled user" do
      get "/koreader/users/auth", headers: sign_in_headers("nina@example.com", AuthenticationHelpers::PASSWORD)
      expect_error(401, 2001)
      get "/koreader/users/auth"
      expect_error(401, 2001)

      signed_in = headers
      user.update!(disabled_at: Time.current)
      get "/koreader/users/auth", headers: signed_in
      expect_error(401, 2001)
      user.update!(disabled_at: nil)
      user.koreader_credential.destroy!
      get "/koreader/users/auth", headers: signed_in
      expect_error(401, 2001)
    end

    it "opens nothing else" do
      get "/api/v1/me", headers: headers
      expect(response).to have_http_status(:unauthorized)
    end

    it "slows down who guesses, without locking the devices that know" do
      20.times { get "/koreader/users/auth", headers: sign_in_headers("nina@example.com", "guess") }
      expect_error(401, 2001)
      get "/koreader/users/auth", headers: sign_in_headers("nina@example.com", "guess")
      expect_error(429, 2000)
      get "/koreader/users/auth", headers: headers
      expect(response).to have_http_status(:ok)
    end
  end

  # The plugin shows the message of a 402.
  it "refuses to register, saying where the password is made" do
    post "/koreader/users/create", params: { username: "eve", password: "0" * 32 }.to_json, headers: { "content-type" => "application/json" }
    expect_error(402, 2005)
    expect(response.parsed_body["message"]).to include("your account page in SnugRead")
    expect(User.count).to eq(0)
  end

  describe "a document that is no book of the library" do
    let(:document) { "0b229176d4e8db7f6d2b5a4952368d7a" }

    it "answers an empty object, then what another device sent" do
      pull(document)
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to eq({})

      freeze_time do
        push(document, progress: "/body/DocFragment[20]/body/p[22]/img.0", metadata: { filename: "a.epub", title: "A", authors: "B" })
        expect(response).to have_http_status(:ok)
        expect(response.parsed_body).to eq("document" => document, "timestamp" => Time.current.to_i)

        pull(document)
        expect(response.parsed_body).to eq("document" => document, "progress" => "/body/DocFragment[20]/body/p[22]/img.0", "percentage" => 0.3281,
          "device" => "Kitchen", "device_id" => "3E8D0F3C5C2F4B0E8F3A", "timestamp" => Time.current.to_i)
      end
      expect(ReadingProgress.count).to eq(0)
    end

    it "stays with its user" do
      push(document)
      other = create(:user)
      pull(document, headers: sign_in_headers(other.email_address, KoreaderCredential.generate(other)))
      expect(response.parsed_body).to eq({})
    end
  end

  describe "a book of the library" do # rubocop:disable RSpec/MultipleMemoizedHelpers
    let(:book) { koreader_epub(library) }
    let(:document) { BookDigest.of_file(book.absolute_path) }
    let(:xpointer) { "/body/DocFragment[2]/body/div/p[2]/text()[1].6" }

    it "moves the reading position, and gives KOReader its own back while nothing is newer" do
      push(document, progress: xpointer, percentage: 0.5)
      progress = user.reading_progresses.sole
      expect(progress).to have_attributes(book:, device_name: "KOReader (Kitchen)", percentage: be_between(0.2, 0.9))
      expect(progress.locator["locations"]["cfi"]).to be_present
      pull(document)
      expect(response.parsed_body).to include("progress" => xpointer, "percentage" => 0.5, "device" => "Kitchen")
    end

    it "gives the place read elsewhere since" do
      push(document, progress: xpointer, percentage: 0.5)
      travel 5.minutes
      ReadingProgress.save_for!(user:, book:, locator: { "href" => "OEBPS/c3.xhtml", "locations" => { "progression" => 0, "cfi" => "epubcfi(/6/6!/4/4/1:0)" } },
        percentage: 0.92, device_name: "Firefox on macOS")
      pull(document)
      expect(response.parsed_body).to include("progress" => "/body/DocFragment[3]/body/p[2]/text()[1].0", "percentage" => 0.92, "device" => "Firefox on macOS",
        "device_id" => "snugread", "timestamp" => Time.current.to_i)

      travel 5.minutes
      push(document, progress: xpointer, percentage: 0.5)
      pull(document)
      expect(response.parsed_body).to include("progress" => xpointer, "device" => "Kitchen")
    end

    it "matches by file name, and after SnugRead rewrote the file" do
      earlier = document
      push(BookDigest.of_name("tale.epub"), progress: xpointer)
      expect(user.reading_progresses.sole.book).to eq(book)

      koreader_epub(create(:library), name: "other.epub", chapters: [ "<p>New.</p>" ]).then { FileUtils.cp(it.absolute_path, book.absolute_path) }
      book.update!(checksum: Digest::SHA256.file(book.absolute_path).hexdigest)
      expect { push(earlier, progress: "/body/DocFragment[1]/body/p", percentage: 0.9) }.to change { user.reading_progresses.sole.reload.updated_at }
    end

    it "marks a finished book as read" do
      push(document, progress: "/body/DocFragment[3]/body/p[2]/text().0", percentage: 1)
      expect(user.reading_progresses.sole.percentage).to eq(1)
      expect(user.reading_sessions.sole).to be_finished
    end

    it "records reading time, and no page for a jump" do
      book = koreader_book(library, "guide.pdf", page_count: 100)
      document = BookDigest.of_file(book.absolute_path)
      push(document, progress: "10", percentage: 0.1)
      travel(5.minutes) { push(document, progress: "14", percentage: 0.14) }
      travel(6.minutes) { push(document, progress: "80", percentage: 0.8) }
      expect(user.reading_sessions.sole).to have_attributes(pages_read: 4, device_name: "KOReader (Kitchen)")
      expect(user.reading_progresses.sole.locator["locations"]["position"]).to eq(80)
    end
  end

  # KOReader sends what a refused push held again and again, and nothing after it: only nonsense is refused.
  describe "requests out of the ordinary" do
    let(:document) { "0b229176d4e8db7f6d2b5a4952368d7a" }

    it "clamps a percentage out of range" do
      push(document, percentage: 1.02)
      expect(response).to have_http_status(:ok)
      expect(user.koreader_positions.sole.percentage).to eq(1)
    end

    it "answers with the codes of the protocol" do
      push(nil)
      expect_error(403, 2004)
      push("../etc/passwd")
      expect_error(403, 2007)
      push(document, percentage: "abc")
      expect_error(403, 2003)
      push(document, progress: nil)
      expect_error(403, 2003)
      put "/koreader/syncs/progress", params: "{nope", headers: headers.merge("content-type" => "application/json")
      expect_error(403, 2003)
      push(document, headers: sign_in_headers("nina@example.com", "guess"))
      expect_error(401, 2001)
      expect(KoreaderPosition.count).to eq(0)
    end

    it "limits each user" do
      headers
      allow(Koreader::ProgressesController.cache_store).to receive(:increment).and_return(301)
      push(document)
      expect_error(429, 2000)
    end
  end
end
