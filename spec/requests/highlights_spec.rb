require "rails_helper"

RSpec.describe "Highlights" do
  let(:user) { create(:user) }
  let(:book) { create(:book, title: "Emma", sort_title: "emma", status: "ready") }
  let(:headers) { { "ACCEPT" => "text/vnd.turbo-stream.html" } }

  def page = Nokogiri::HTML(response.body)

  it "asks to sign in" do
    create(:user)
    get highlights_path
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "teaches how to highlight when there is nothing yet" do
      get highlights_path
      expect(response.body).to include("Passages you highlight gather here")
      expect(page.css("form[role=search] #highlights_words")).to be_empty
    end

    it "lists my highlights by book, escaped, with a link to the place" do
      create(:annotation, user:, book:, text: "<b>sea</b>\n\nand sky", note: "mine & only")
      create(:annotation, book:, text: "someone else's")
      get highlights_path

      expect(page.css(".sr-passage").size).to eq(1)
      expect(page.at_css(".sr-passage__quote").inner_html).to include("&lt;b&gt;sea&lt;/b&gt;<br><br>and sky")
      expect(page.at_css(".sr-passage__note").text).to include("mine & only")
      expect(page.at_css(".sr-passage__meta a")["href"]).to start_with("#{book_reader_path(book)}?")
      expect(response.body).not_to include("someone else")
    end

    it "searches, filters by book and marks the words" do
      create(:annotation, user:, book:, text: "la forêt profonde")
      create(:annotation, user:, text: "la forêt claire")
      get highlights_path(words: "foret", book_id: book.id)
      expect(page.css(".sr-passage mark").map(&:text)).to eq([ "forêt" ])
      expect(page.at_css("a[href*='.md']")["href"]).to eq(highlights_path(format: :md, words: "foret", book_id: book.id))

      get highlights_path(words: "nothing like it")
      expect(response.body).to include("No highlight matches")
    end

    it "answers to any parameter" do
      create(:annotation, user:, book:)
      [ { words: { a: 1 } }, { words: [ "x" ] }, { book_id: "abc" }, { book_id: { a: 1 } }, { page: "99" } ].each do |params|
        get highlights_path(params)
        expect(response.status).to be_in([ 200, 302 ])
      end
    end

    it "keeps the highlights of a book that is gone, without a link into it" do
      create(:annotation, user:, book:)
      book.update!(status: "missing", removed_at: Time.current)
      get highlights_path
      expect(page.at_css(".sr-pill").text.strip).to eq("Book not available")
      expect(page.css(".sr-passage a, section h2 a")).to be_empty
    end

    it "exports all of them or those found" do
      create(:annotation, user:, book:, text: "in Emma")
      create(:annotation, user:, text: "elsewhere")
      create(:annotation, text: "not mine")

      get highlights_path(format: :md)
      expect(response.media_type).to eq("text/markdown")
      expect(response.headers["Content-Disposition"]).to include("attachment", "snugread-highlights.md")
      expect(response.body).to include("# Emma", "> in Emma", "> elsewhere")
      expect(response.body).not_to include("not mine")

      get highlights_path(format: :md, book_id: book.id)
      expect(response.body).not_to include("elsewhere")
    end

    describe "those that come back" do
      let!(:highlight) do
        create(:reading_progress, user:, book:, percentage: 0.5)
        create(:annotation, user:, book:, created_at: 1.month.ago)
      end

      def returning = page.css(".sr-returning__item")

      it "are on the home page, whether there are several libraries or one" do
        get library_path(book.library.slug)
        expect(returning.size).to eq(1)

        create(:library)
        get library_path(book.library.slug)
        expect(returning).to be_empty
        get root_path
        expect(returning.size).to eq(1)
      end

      it "leave no trace on the home page when there are none" do
        highlight.update!(created_at: 1.day.ago)
        get library_path(book.library.slug)
        expect(response.body).not_to include("From your highlights")
      end

      it "say when they come back, and leave the page" do
        get library_path(book.library.slug)
        patch keep_highlight_path(highlight), headers: headers
        expect(response.body).to include("You&#39;ll see it again on #{(Date.current + 14).strftime("%B %-d")}.")
        get library_path(book.library.slug)
        expect(returning).to be_empty
      end

      it "can be dismissed, then brought back at once" do
        get library_path(book.library.slug)
        patch dismiss_highlight_path(highlight), headers: headers
        expect(response.body).to include("This one won&#39;t come back.", "Undo")
        patch restore_highlight_path(highlight), headers: headers
        expect(response.body).to include("Not this one")
      end

      it "work without JavaScript" do
        get library_path(book.library.slug)
        patch dismiss_highlight_path(highlight)
        expect(response).to redirect_to(root_path)
        expect(flash[:notice]).to eq("This one won't come back.")
      end

      it "only answer to their reader" do
        theirs = create(:highlight_return)
        %i[ keep dismiss restore ].each do |answer|
          patch polymorphic_path([ answer, :highlight ], id: theirs.annotation_id), headers: headers
          expect(response).to have_http_status(:not_found)
        end
        expect(theirs.reload).to have_attributes(due_on: nil, dismissed_at: nil)
      end

      it "change with the day of the reader's time zone" do
        2.times { create(:annotation, user:, book:, created_at: 1.month.ago) }
        travel_to Time.utc(2027, 3, 10, 10)
        create_list(:annotation, 3, user:, book:, created_at: 1.month.ago)
        cookies[:time_zone] = "Pacific/Auckland" # 23:00
        get library_path(book.library.slug)
        first = returning.pluck("id")
        travel_to Time.utc(2027, 3, 10, 11, 30)
        get library_path(book.library.slug)
        expect(returning.pluck("id") & first).to be_empty
      end
    end
  end
end
