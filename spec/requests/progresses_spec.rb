require "rails_helper"

RSpec.describe "Reading progress (web)" do
  let(:user) { create(:user) }
  let(:book) { create(:book, status: "ready") }
  let(:locator) { { "href" => "ch1.xhtml", "locations" => { "totalProgression" => 0.25, "cfi" => "epubcfi(/6/2)" } } }
  let(:headers) { { "CONTENT_TYPE" => "application/json", "HTTP_USER_AGENT" => "Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0" } }

  def save(payload, as: headers)
    put book_progress_path(book), params: payload.to_json, headers: as
  end

  it "redirects to sign-in when signed out" do
    create(:user)
    save({ locator: locator, percentage: 0.25 })
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "saves the position for the current user and names the device" do
      save({ locator: locator, percentage: 0.25 })

      expect(response).to have_http_status(:no_content)
      expect(user.reading_progresses.sole).to have_attributes(book: book, locator: locator, percentage: 0.25, device_name: "Firefox on Linux")
    end

    it "updates the same row on the next save" do
      save({ locator: locator, percentage: 0.25 })
      save({ locator: locator, percentage: 0.5 })

      expect(user.reading_progresses.pluck(:percentage)).to eq([ 0.5 ])
    end

    it "records a reading session and extends it on the next save" do
      save({ locator: locator, percentage: 0.05 })
      save({ locator: locator, percentage: 0.08 })

      expect(user.reading_sessions.sole).to have_attributes(book: book, progress_delta: 0.08, device_name: "Firefox on Linux")
    end

    it "records nothing when the save is rejected" do
      save({ locator: {}, percentage: 0.1 })
      expect(user.reading_sessions).to be_none
    end

    it "never touches another user's progress" do
      other = create(:reading_progress, book: book, percentage: 0.9)
      save({ locator: locator, percentage: 0.25 })

      expect(other.reload.percentage).to eq(0.9)
      expect(ReadingProgress.count).to eq(2)
    end

    it "answers 422 on an invalid locator, percentage or malformed body" do
      [ { locator: "text", percentage: 0.1 }, { locator: {}, percentage: 0.1 }, { locator: locator, percentage: 2 },
        { locator: { href: "a", title: "x" * 11_000 }, percentage: 0.1 } ].each do |payload|
        save(payload)
        expect(response).to have_http_status(:unprocessable_content)
      end
      put book_progress_path(book), params: "{oops", headers: headers
      expect(response).to have_http_status(:unprocessable_content)
      expect(user.reading_progresses).to be_none
    end

    it "answers 404 for an unknown book" do
      put book_progress_path(book_id: 0), params: { locator: locator, percentage: 0.1 }.to_json, headers: headers
      expect(response).to have_http_status(:not_found)
    end
  end
end
