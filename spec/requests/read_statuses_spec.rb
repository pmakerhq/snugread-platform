require "rails_helper"

RSpec.describe "Read statuses", :library_roots, type: :request do
  let(:user) { create(:user) }
  let(:library) { create(:library, name: "Novels") }
  let!(:book) { create(:book, library:, title: "Emma", sort_title: "emma", status: "ready") }

  def status_of(owner = user, target = book) = owner.read_statuses.find_by(book: target)&.status

  context "when signed out" do
    before { user }

    it "redirects to sign-in" do
      put book_read_status_path(book, status: "read")

      expect(response).to redirect_to(new_session_path)
    end
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "sets, changes and clears the status" do
      put book_read_status_path(book, status: "to_read")
      expect(status_of).to eq("to_read")

      put book_read_status_path(book, status: "read")
      expect(status_of).to eq("read")

      delete book_read_status_path(book)
      expect(status_of).to be_nil
    end

    it "answers Turbo Stream with the control, badge and card menu" do
      put book_read_status_path(book, status: "reading"), as: :turbo_stream

      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include(%(target="read_status_book_#{book.id}"), %(target="read_badge_book_#{book.id}"), %(target="card_menu_book_#{book.id}"))
    end

    it "redirects back without Turbo" do
      put book_read_status_path(book, status: "read")

      expect(response).to redirect_to(book_path(book))
    end

    it "rejects an unknown status with 422" do
      put book_read_status_path(book, status: "abandoned")

      expect(response).to have_http_status(:unprocessable_content)
      expect(status_of).to be_nil
    end

    it "ignores a user_id param" do
      other = create(:user)
      put book_read_status_path(book, status: "read", user_id: other.id)

      expect(status_of(other)).to be_nil
      expect(status_of).to eq("read")
    end

    it "does not touch the status of another user" do
      other = create(:user)
      create(:read_status, user: other, book:, status: :read)
      put book_read_status_path(book, status: "to_read")
      delete book_read_status_path(book)

      expect(status_of(other)).to eq("read")
    end

    it "404s for a book that is not browsable" do
      book.update!(removed_at: Time.current)
      put book_read_status_path(book, status: "read")

      expect(response).to have_http_status(:not_found)
    end

    it "shows the user's own status on the book page and cards" do
      create(:read_status, user:, book:, status: :reading)
      create(:read_status, user: create(:user), book:, status: :read)

      get book_path(book)
      expect(response.body).to include('aria-pressed="true"')
      expect(response.body).to match(/aria-pressed="true"[^>]*>\s*Reading/)

      get library_path(library.slug)
      expect(response.body).to include("sr-pill--reading")
      expect(response.body).not_to include("sr-pill--success")
    end
  end
end
