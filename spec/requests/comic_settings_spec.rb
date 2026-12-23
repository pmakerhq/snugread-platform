require "rails_helper"

RSpec.describe "Comic settings", :library_roots, type: :request do
  let(:library) { create(:library) }
  let!(:user) { create(:user) }
  let(:book) do
    build_cbz(Pathname(library.path).join("saga.cbz"), info: comic_info("<Manga>YesAndRightToLeft</Manga>"))
    create(:book, library:, relative_path: "saga.cbz", format: "cbz", status: "ready", checksum: SecureRandom.hex(32))
  end

  def save(settings, target = book) = patch(book_comic_settings_path(target), params: { comic_settings: settings }, as: :json)

  it "redirects to sign-in when signed out" do
    save({ layout: "double" })
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "saves the choices, which come back with the pages" do
      save({ layout: "double", standalone_pages: [ 2 ] })
      expect(response).to have_http_status(:no_content)

      get book_pages_path(book)
      expect(response.parsed_body["settings"]).to eq("direction" => "rtl", "layout" => "double", "standalone_pages" => [ 2 ])
    end

    it "puts every page back in pairs with an empty list" do
      save({ standalone_pages: [ 2 ] })
      save({ standalone_pages: [] })
      expect(ComicSetting.for(user:, book:)[:standalone_pages]).to eq([])
    end

    it "rejects invalid values with 422 and never touches another user" do
      save({ layout: "triple" })
      expect(response).to have_http_status(:unprocessable_content)

      other = create(:user)
      save({ layout: "scroll", user_id: other.id })
      expect(ComicSetting.pluck(:user_id)).to eq([ user.id ])
    end

    it "answers 404 for a removed book and a book that is not a comic" do
      save({ layout: "double" }, create(:book, format: "epub", status: "ready"))
      expect(response).to have_http_status(:not_found)

      book.update!(removed_at: Time.current)
      save({ layout: "double" })
      expect(response).to have_http_status(:not_found)
    end
  end
end
