require "rails_helper"

RSpec.describe "Uploads", :library_roots do
  let(:library) { create(:library) }
  let(:dir) { Pathname(Dir.mktmpdir("snugread-upload")) }

  after { FileUtils.rm_rf(dir) }

  def epub(name, title)
    sample_books.epub(dir.join(name), title: title, author: "Jane Doe")
    Rack::Test::UploadedFile.new(dir.join(name), "application/epub+zip")
  end

  context "when signed in" do
    before { sign_in_as(create(:user)) }

    it "shows the upload page" do
      get new_library_upload_path(library)

      expect(response.body).to include("Drop books here").and include(library.name)
    end

    it "answers 201 for a stored file" do
      post library_uploads_path(library, format: :json), params: { files: [ epub("a.epub", "A") ] }

      expect(response).to have_http_status(:created)
      expect(response.parsed_body).to include("status" => "created", "book_id" => Book.last.id)
    end

    it "answers 409 for a duplicate and 422 for unsupported content" do
      file = epub("a.epub", "A")
      post library_uploads_path(library, format: :json), params: { files: [ file ] }
      post library_uploads_path(library, format: :json), params: { files: [ epub("again.epub", "A") ] }
      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body["status"]).to eq("duplicate")

      File.write(dir.join("x.epub"), "nope")
      post library_uploads_path(library, format: :json), params: { files: [ Rack::Test::UploadedFile.new(dir.join("x.epub")) ] }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["status"]).to eq("invalid")
    end

    it "renders the results of a plain multi-file form" do
      post library_uploads_path(library), params: { files: [ epub("a.epub", "A"), epub("b.epub", "B") ] }

      expect(response.body).to include("2 books added to #{library.name}.")
      expect(library.books.count).to eq(2)
    end

    it "links each stored or duplicate file of a plain form to its book" do
      post library_uploads_path(library), params: { files: [ epub("a.epub", "A") ] }
      post library_uploads_path(library), params: { files: [ epub("again.epub", "A") ] }

      expect(response.body).to include("Already in").and include("Open the book").and include(book_path(library.books.sole))
    end

    it "redirects an empty HTML form back" do
      post library_uploads_path(library)

      expect(response).to redirect_to(new_library_upload_path(library))
    end

    it "is not found for an external library" do
      external = create(:library, kind: :external, path: library_root.parent.join("books").tap(&:mkpath).to_s)

      get new_library_upload_path(external)
      expect(response).to have_http_status(:not_found)
      post library_uploads_path(external, format: :json), params: { files: [ epub("a.epub", "A") ] }
      expect(response).to have_http_status(:not_found)
    end

    it "rate limits uploads" do
      121.times { post library_uploads_path(library, format: :json) }

      expect(response).to have_http_status(:too_many_requests)
    end
  end

  it "redirects guests to sign in" do
    create(:user)
    get new_library_upload_path(library)

    expect(response).to redirect_to(new_session_path)
  end
end
