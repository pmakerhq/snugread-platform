require "rails_helper"

RSpec.describe "Book covers", :library_roots, type: :request do
  let(:library) { create(:library) }
  let(:book) { create(:book, library: library, title: "Cover Book", status: "ready") }

  def upload(bytes, filename: "cover.png", type: "image/png")
    file = Tempfile.new([ "cover", File.extname(filename) ], binmode: true).tap { _1.write(bytes) && _1.flush }
    patch book_cover_path(book), params: { book: { cover: Rack::Test::UploadedFile.new(file.path, type, original_filename: filename) } }
  end

  def png(width: 200, height: 300) = Snugread::SampleBooks.cover_image("Cover", "Book", format: ".png", width: width, height: height)

  context "when signed in as an admin" do
    before { sign_in_as(create(:user, :admin)) }

    it "replaces the cover and locks it, visible on the book page at once", :aggregate_failures do
      upload(png)
      expect(response).to redirect_to(edit_book_path(book))
      expect(book.reload.cover).to be_attached
      expect(book.locked_fields).to eq([ "cover" ])

      key = book.cover.blob.key
      upload(png(width: 220))
      expect(book.reload.cover.blob.key).not_to eq(key)
    end

    it "saves every uploaded cover into the EPUB" do
      expect { upload(png) }.to have_enqueued_job(MetadataWriteBackJob).with(book)
      expect { upload(png(width: 220)) }.to have_enqueued_job(MetadataWriteBackJob).with(book)
    end

    it "rejects a PDF renamed .jpg", :aggregate_failures do
      upload("%PDF-1.4\n%fake\n", filename: "cover.jpg", type: "image/jpeg")
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('id="book_cover_error"')
      expect(book.reload.cover).not_to be_attached
    end

    it "rejects a too small image" do
      upload(png(width: 50, height: 50))
      expect(response).to have_http_status(:unprocessable_content)
      expect(book.reload.cover).not_to be_attached
    end

    it "rejects an oversized file" do
      stub_const("Book::COVER_MAX_SIZE", 1.kilobyte) if Book.const_defined?(:COVER_MAX_SIZE)
      allow_any_instance_of(ActiveStorage::Blob).to receive(:byte_size).and_return(11.megabytes) # rubocop:disable RSpec/AnyInstance
      upload(png)
      expect(response).to have_http_status(:unprocessable_content)
      expect(book.reload.cover).not_to be_attached
    end

    it "asks for a file when none is sent" do
      patch book_cover_path(book)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "removes the cover and locks it", :aggregate_failures do
      attach_cover(book)
      delete book_cover_path(book)
      expect(response).to redirect_to(edit_book_path(book))
      expect(book.reload.cover).not_to be_attached
      expect(book.locked_fields).to eq([ "cover" ])
    end

    it "unlocks the cover and re-runs the analysis from the file", :aggregate_failures do
      book.update!(locked_fields: [ "cover" ], metadata_sources: { "cover" => "user" })
      expect { patch book_cover_path(book, source: "file") }.to have_enqueued_job(BookAnalysisJob).with(book)
      expect(book.reload.locked_fields).to be_empty
      expect(book.metadata_sources).not_to have_key("cover")
    end
  end

  it "forbids members and anonymous visitors", :aggregate_failures do
    create(:user)
    patch book_cover_path(book, source: "file")
    expect(response).to redirect_to(new_session_path)

    sign_in_as(create(:user))
    patch book_cover_path(book, source: "file")
    expect(response).to have_http_status(:forbidden)
    delete book_cover_path(book)
    expect(response).to have_http_status(:forbidden)
  end
end
