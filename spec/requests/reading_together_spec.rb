require "rails_helper"

# What one reader gets of another, on every page and frame.
RSpec.describe "Reading together", :library_roots do
  let(:book) { novel(create(:library)) }
  let(:camille) { create(:user, name: "Camille") }
  let(:ana) { create(:user, name: "Ana") }
  let(:frame) { { "Turbo-Frame" => "reading_together_panel" } }

  it "asks to sign in" do
    create(:user)
    [ [ :get, book_reading_together_path(book) ], [ :post, book_shared_goals_path(book) ], [ :put, shared_goal_membership_path(1) ], [ :delete, shared_goal_path(1) ],
      [ :delete, shared_goal_member_path(1, 1) ], [ :put, book_annotation_share_path(book, 1) ] ].each do |verb, path|
      public_send(verb, path)
      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "a shared note" do
    let!(:note) { note_on(camille, book, "two", "Delta", note: "Look at this", shared: false) }

    it "is shared by its author, who gives a name the first time, and withdrawn" do # rubocop:disable RSpec/ExampleLength
      camille.update!(name: nil)
      sign_in_as(camille)
      put book_annotation_share_path(book, note), headers: { "Turbo-Frame" => "note_share" }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Your name", %(id="note_share"))

      put book_annotation_share_path(book, note), params: { name: "  Cam " }
      expect([ note.reload.shared?, camille.reload.name ]).to eq([ true, "Cam" ])
      expect(response).to redirect_to(book_path(book))

      token = note.share_token
      put book_annotation_share_path(book, note)
      expect(note.reload.share_token).to eq(token)
      delete book_annotation_share_path(book, note), headers: { "Turbo-Frame" => "note_share" }
      expect(note.reload.share_token).to be_nil
      expect(response).to redirect_to(book_annotation_share_path(book, note))
    end

    it "goes private again when a device that knew it as private sends another text" do
      note.update!(shared: true)
      sign_in_as(camille)
      patch book_annotation_path(book, note), params: { note: "Look at that", previous_note: "Look at this", previous_shared: true }, as: :json
      expect(note.reload).to have_attributes(note: "Look at that", shared?: true)
      patch book_annotation_path(book, note), params: { color: "blue" }, as: :json
      expect(note.reload).to be_shared
      patch book_annotation_path(book, note), params: { note: "Just for me", previous_note: "Look at this", previous_shared: false }, as: :json
      expect(note.reload).not_to be_shared
    end

    it "opens the reader at its words, only for who has read past it" do # rubocop:disable RSpec/ExampleLength
      native = { "href" => "OEBPS/two.xhtml", "locations" => { "progression" => 0.1 }, "text" => { "before" => "", "highlight" => "Delta", "after" => "Epsilon" } }
      note.update!(shared: true, locator: native)
      link = book_reader_path(book, shared_note: note.share_token)
      opened = -> { get(link) && JSON.parse(Nokogiri::HTML(response.body).at_css("[data-reader-resume-value]")["data-reader-resume-value"]) }
      sign_in_as(ana)
      read_to(ana, book, "three")
      get book_reading_together_path(book), headers: frame
      expect(response.body).to include(%(href="#{link}"))
      expect(opened.call).to include(native)
      expect(response.headers["Cache-Control"]).to include("no-store")

      # Not read yet, then withdrawn: the reader opens where the user is, as with an unknown note.
      read_to(ana, book, "one")
      expect(opened.call).to include("href" => "OEBPS/one.xhtml")
      read_to(ana, book, "three")
      note.update!(shared: false)
      expect(opened.call).to include("href" => "OEBPS/three.xhtml")
    end

    it "is never in a page kept on a device, nor is a name" do # rubocop:disable RSpec/ExampleLength
      note.update!(shared: true)
      goal = SharedGoal.start!(user: camille, book:, percentage: 1)
      read_to(ana, book, "three")
      goal.join!(ana)
      sign_in_as(ana)
      get kept_books_path(format: :json, ids: book.id)
      kept = response.parsed_body["books"]
      expect(kept.sole["id"]).to eq(book.id)
      [ book_reader_path(book, keep: 1), book_annotations_path(book, format: :json), book_annotations_path(book, panel: 1) ].each do |path|
        get path
        expect(response).to have_http_status(:ok)
        expect(response.body).not_to include("Camille", "Look at this", note.share_token)
      end

      note.update!(shared: false)
      goal.destroy!
      get kept_books_path(format: :json, ids: book.id)
      expect(response.parsed_body["books"]).to eq(kept)
    end

    it "answers the same for a note of someone else and one that does not exist, admins included" do
      note.update!(shared: true)
      sign_in_as(create(:user, :admin, :named))
      [ note.id, 0 ].each do |id|
        get book_annotation_share_path(book, id)
        expect(response).to have_http_status(:not_found)
        delete book_annotation_share_path(book, id)
        expect(response).to have_http_status(:not_found)
      end
      expect(note.reload).to be_shared
    end

    it "reaches a reader once they have read past it, on every page and frame" do # rubocop:disable RSpec/ExampleLength
      note.update!(shared: true)
      sign_in_as(ana)
      read_to(ana, book, "one")
      paths = [ book_reading_together_path(book), book_path(book), book_reader_path(book), book_annotations_path(book, panel: 1), highlights_path, library_path(book.library.slug) ]
      paths.each do |path|
        get path
        expect(response).to have_http_status(:ok), "#{path} #{response.location}"
        expect(response.body).not_to match(/Camille|Look at this|#{note.share_token}|Delta/), path
      end
      get book_reading_together_path(book)
      empty = response.body

      note.update!(shared: false)
      get book_reading_together_path(book)
      expect(response.body.gsub(/nonce="[^"]*"|content="[^"]*"/, "")).to eq(empty.gsub(/nonce="[^"]*"|content="[^"]*"/, ""))

      note.update!(shared: true)
      read_to(ana, book, "three")
      get book_reading_together_path(book), headers: frame
      expect(response.body).to include("Camille", "Look at this", "Delta", "reading_together_panel")
      expect(response.headers["Cache-Control"]).to include("no-store")
      # The other pages never hold it: a kept page would show it after its author withdrew it.
      paths.drop(1).each do |path|
        get path
        expect(response.body).not_to match(/Look at this|#{note.share_token}/), path
      end
    end

    it "is not in the highlights, the export or the search of another reader" do
      note.update!(shared: true)
      read_to(ana, book, "three")
      sign_in_as(ana)
      get highlights_path(q: "Delta")
      expect(response.body).not_to include("Look at this")
      get book_annotations_path(book, format: :md)
      expect(response.body).not_to include("Look at this")
    end
  end

  describe "a stopping point" do
    let(:goal) { SharedGoal.start!(user: camille, book:, percentage: stop) }

    def stop = section(book, "two").end_fraction.floor(4)

    it "is chosen among the chapters, and ended" do
      sign_in_as(camille)
      get new_book_shared_goal_path(book)
      expect(response.body).to include("Chapter two", "Read up to the end of", "the book")
      post book_shared_goals_path(book), params: { percentage: stop }
      expect(response).to redirect_to(book_path(book))
      expect(camille.shared_goals.sole).to have_attributes(title: "Chapter two")

      post book_shared_goals_path(book), params: { percentage: 7 }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Stopping point is not in the book")

      delete shared_goal_path(camille.shared_goals.sole)
      expect(SharedGoal.count).to eq(0)
    end

    it "is a page for a PDF or a comic" do
      pdf = create(:book, status: "ready", format: "pdf", page_count: 120)
      sign_in_as(camille)
      get new_book_shared_goal_path(pdf)
      expect(response.body).to include("Page to stop at, from 1 to 120")
      post book_shared_goals_path(pdf), params: { page: 40 }
      expect(camille.shared_goals.sole.page).to eq(40)
    end

    it "asks for a name before joining" do
      ana.update!(name: nil)
      sign_in_as(ana)
      put shared_goal_membership_path(goal)
      expect(response).to have_http_status(:unprocessable_content)
      put shared_goal_membership_path(goal), params: { name: "x" * 41 }
      expect(response).to have_http_status(:unprocessable_content)
      put shared_goal_membership_path(goal), params: { name: "Ana" }
      expect(response).to redirect_to(book_path(book))
      expect(goal.members.joined.map(&:user)).to contain_exactly(camille, ana)
    end

    it "shows members whether each got there, and never how far anyone else is" do # rubocop:disable RSpec/ExampleLength
      goal.join!(ana)
      read_to(camille, book, "one", share: 0.5)
      position = (camille.reading_progresses.sole.percentage * 100).round
      sign_in_as(ana)
      get book_reading_together_path(book)
      expect(response.body).to include("Camille", "On the way", "You are at 0%")
      expect(response.body).not_to match(/There<|Chapter two|#{position}%/)

      read_to(camille, book, "two")
      get book_reading_together_path(book)
      expect(response.body).to include("There")
      read_to(ana, book, "two")
      get book_reading_together_path(book)
      expect(response.body).to include("Everyone is there.", "Chapter two")
    end

    it "shows those who did not join who suggests it, and neither who joined nor who got there" do
      goal.join!(ana)
      read_to(ana, book, "three")
      sign_in_as(create(:user))
      [ library_path(book.library.slug), book_reading_together_path(book) ].each do |path|
        get path
        expect(response.body).to include("Camille suggests reading together:")
        expect(response.body).not_to match(/Ana\b|On the way|There<|Chapter two/), path
      end
    end

    it "leaves the home page once declined, and stays on the page of the book" do
      sign_in_as(ana)
      delete shared_goal_membership_path(goal)
      get library_path(book.library.slug)
      expect(response.body).not_to include("Camille")
      get book_reading_together_path(book)
      expect(response.body).to include("Camille suggests reading together:")
    end

    it "is ended and changed by who started it only" do # rubocop:disable RSpec/ExampleLength
      goal.join!(ana)
      sign_in_as(ana)
      delete shared_goal_path(goal)
      expect(response).to have_http_status(:not_found)
      delete shared_goal_member_path(goal, camille.id)
      expect(response).to have_http_status(:not_found)
      expect(goal.reload.members.joined.count).to eq(2)

      sign_in_as(camille)
      delete shared_goal_member_path(goal, camille.id)
      expect(response).to have_http_status(:not_found)
      delete shared_goal_member_path(goal, ana.id)
      expect(response).to redirect_to(book_path(book))

      sign_in_as(ana)
      put shared_goal_membership_path(goal)
      expect(response).to have_http_status(:not_found)
      get book_reading_together_path(book)
      expect(response.body).not_to include("Camille")
    end
  end

  it "is not there for someone alone on their instance" do
    sign_in_as(camille)
    [ book_path(book), book_reader_path(book), library_path(book.library.slug) ].each do |path|
      get path
      expect(response.body).not_to include("Reading together"), path
    end
  end

  it "keeps the name that goes with something shared" do
    note = note_on(camille, book, "one", "Alpha")
    sign_in_as(camille)
    patch account_path, params: { user: { name: "" } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(camille.reload.name).to eq("Camille")
    note.update!(shared: false)
    patch account_path, params: { user: { name: "" } }
    expect(camille.reload.name).to be_nil
  end
end
