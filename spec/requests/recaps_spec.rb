require "rails_helper"

RSpec.describe "Story so far and characters", :library_roots do
  include ActiveJob::TestHelper

  let(:user) { create(:user) }
  let(:book) { started_book(StartedBooks::LONG_NOVEL) }
  let(:spoilers) { StartedBooks::SPOILERS }

  before { sign_in_as(user) }

  def text = Nokogiri::HTML(response.body).at("turbo-frame").text.squish

  describe "without the assistant" do
    it "shows where the reader stopped, and nothing further" do
      read_until(user, book, 2, 1)
      get book_recap_path(book)

      expect(text).to include("Where you stopped", "They walked by the river", "Chapters read", "Chapter 1")
      expect(text).not_to match(spoilers)
      expect(text).not_to match(/assistant|sum up/i)
    end

    it "says so when nothing was read" do
      get book_recap_path(book)
      expect(text).to include("Nothing read yet")
      get book_characters_path(book)
      expect(text).to include("No names yet")
    end

    it "lists the names met, and answers about others as if they did not exist" do
      read_until(user, book, 2, 1)
      get book_characters_path(book)
      expect(text).to include("Mr. Darcy")
      expect(text).not_to match(spoilers)

      get book_character_path(book, name: "Wickham")
      expect(text).to include("Not in what you have read")
      get book_character_path(book, name: "Mr Darcy")
      expect(text).to include("danced only once")
      expect(text).not_to match(/eloped|married|assistant/)
    end

    it "asks nothing of a model" do
      read_until(user, book, 1)
      expect { post book_recap_path(book) }.not_to change(AssistantRequest, :count)
      expect { post book_character_path(book, name: "Mr. Bennet") }.not_to change(AssistantRequest, :count)
    end

    it "escapes the text of the book and the name asked for" do
      nasty = started_book({ "One" => [ "Then Ann said <script>alert(1)</script> to Ann.", "The end." ] }, title: "Nasty")
      read_until(user, nasty, 0, 1)
      get book_recap_path(nasty)
      expect(response.body).to include("&lt;script&gt;").and(satisfy { !_1.include?("<script>alert") })
      get book_character_path(nasty, name: "<img src=x>Ann")
      expect(response.body).not_to include("<img src=x>")
    end

    it "gives the passages twenty at a time" do
      crowd = started_book({ "One" => Array.new(25) { "Emma sat down by the fire number #{_1}. #{"Nobody else spoke that evening in the house. " * 12}" }, "Two" => [ "The end.", "Fin." ] }, title: "Crowd")
      read_until(user, crowd, 1)
      get book_character_path(crowd, name: "Emma")
      expect(response.body.scan("<mark>").size).to eq(20)
      get book_character_path(crowd, name: "Emma", page: 2)
      expect(response.body.scan("<mark>").size).to eq(5)
      get book_character_path(crowd, name: "Emma", page: 9)
      expect(text).to include("Not in what you have read")
    end

    it "goes back to the list without a usable name" do
      get book_character_path(book, name: "…")
      expect(response).to redirect_to(book_characters_path(book))
      get book_character_path(book, name: { a: 1 })
      expect(response).to have_http_status(:ok).or redirect_to(book_characters_path(book))
    end
  end

  describe "with the assistant" do
    before do
      use_reading_assistant
      read_until(user, book, 2, 1)
    end

    it "offers to sum up, waits, then shows a recap for each chapter" do
      get book_recap_path(book)
      expect(text).to include("Sum up what I have read")
      expect(sent_to_model).to be_empty

      post book_recap_path(book)
      expect(response).to redirect_to(book_recap_path(book))
      follow_redirect!
      expect(text).to include("Summing up part 1 of 3. You can keep reading.")

      perform_enqueued_jobs
      get book_recap_path(book)
      expect(text).to include("Summing up part 2 of 3", "Mr. Bennet and his lady talk.")

      2.times { perform_enqueued_jobs }
      get book_recap_path(book)
      expect(text).to include("Mr. Bennet and his lady talk.", "They walk by the river.", "It can be wrong.")
      expect(text).not_to include("Sum up what I have read")
    end

    it "says what went wrong and lets the reader try again" do
      AssistantRequest.create!(user:, book:, status: :unavailable)
      get book_recap_path(book)
      expect(text).to include("The assistant cannot be reached", "Try again", "Where you stopped")

      AssistantRequest.first.update!(status: :pending, retry_at: 5.minutes.from_now)
      get book_recap_path(book)
      expect(text).to include("It tries again in 5 minutes")
    end

    it "says who a character is so far, until the reader goes back" do
      stub_ollama({ "description" => "A proud man." })
      perform_enqueued_jobs { post book_character_path(book, name: "Mr. Darcy") }
      follow_redirect!
      expect(text).to include("A proud man.", "Where you met this name")

      read_until(user, book, 1, 2)
      get book_character_path(book, name: "Mr. Darcy")
      expect(text).not_to include("A proud man.")
      expect(text).to include("Ask the assistant who this is")
    end

    it "keeps what one user asked from the others" do
      stub_ollama({ "description" => "A proud man." })
      perform_enqueued_jobs { post book_character_path(book, name: "Mr. Darcy") }
      sign_in_as(create(:user))
      get book_character_path(book, name: "Mr. Darcy")
      expect(text).not_to include("A proud man.")
    end
  end

  describe "the offer to someone back after two weeks" do
    let(:offer) { "Need a reminder?" }

    def open_after(days)
      user.reading_progresses.find_by(book:).update_columns(updated_at: days.days.ago)
      get book_reader_path(book)
      response.body
    end

    it "comes once, and again after another absence" do
      read_until(user, book, 1)
      expect(open_after(13)).not_to include(offer)
      expect(open_after(14)).to include(offer)
      get book_reader_path(book)
      expect(response.body).not_to include(offer)

      travel(20.days) { read_until(user, book, 1, 2) }
      travel(40.days) do
        get book_reader_path(book)
        expect(response.body).to include(offer)
      end
    end

    it "does not come for a finished book, or for a link to a place" do
      read_until(user, book, 1)
      user.reading_progresses.update_all(updated_at: 20.days.ago)
      get book_reader_path(book, highlight: create(:annotation, user:, book:).id)
      expect(response.body).not_to include(offer)

      finish(user, book)
      expect(open_after(20)).not_to include(offer)
    end

    it "waits for the reader when a browser fetches the page to keep it" do
      read_until(user, book, 1)
      user.reading_progresses.update_all(updated_at: 20.days.ago)
      get book_reader_path(book, keep: 1)
      expect(response.body).to include("story_panel")
      expect(response.body).not_to include(offer)

      get book_reader_path(book)
      expect(response.body).to include(offer)
    end

    describe "with a position sent long after it was read" do
      before do
        read_until(user, book, 1)
        user.reading_progresses.update_all(updated_at: 40.days.ago)
      end

      def send_late(read_at) = ReadingProgress.save_for!(user:, book:, locator: user.reading_progresses.sole.locator, percentage: 0.4, read_at:)

      it "counts from the day it was read, and says so" do
        send_late(19.days.ago)
        get book_reader_path(book)
        expect(response.body).to include(offer, "19 days")
      end

      it "does not come twice for one absence" do
        get book_reader_path(book)
        expect(response.body).to include(offer)
        send_late(19.days.ago)
        get book_reader_path(book)
        expect(response.body).not_to include(offer)
      end
    end
  end

  it "leaves the tools out of a book without text" do
    empty = create(:book, library: book.library, format: "epub", status: "ready")
    get book_reader_path(empty)
    expect(response.body).not_to include("story_panel")
    get book_reader_path(book)
    expect(response.body).to include("story_panel", "characters_panel")
  end
end
