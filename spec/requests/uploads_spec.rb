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

    context "with a file sent in chunks" do
      let(:cache) { Pathname(Dir.mktmpdir("snugread-chunks")) }
      let(:bytes) { sample_books.epub(dir.join("a.epub"), title: "A", author: "Jane Doe").then { dir.join("a.epub").binread } }

      before { allow(ResumableUpload).to receive(:root).and_return(cache) }
      after { FileUtils.rm_rf(cache) }

      def start(length)
        post "/uploads", headers: { "Tus-Resumable" => "1.0.0", "Upload-Length" => length.to_s }
        response.headers["Location"]
      end

      def send_chunk(url, offset, data)
        patch url, params: data, headers: { "Tus-Resumable" => "1.0.0", "Upload-Offset" => offset.to_s, "Content-Type" => "application/offset+octet-stream" }
      end

      def finish(url, filename: "a.epub")
        post library_uploads_path(library, format: :json), params: { upload_id: url.split("/").last, filename: filename }, as: :json
      end

      it "stores the reassembled file and empties the cache" do
        url = start(bytes.bytesize)
        send_chunk(url, 0, bytes.byteslice(0, 100))
        send_chunk(url, 100, bytes.byteslice(100..))
        finish(url)

        expect(response).to have_http_status(:created)
        expect(library.books.sole).to have_attributes(checksum: Digest::SHA256.hexdigest(bytes), title: "a")
        expect(cache.children).to be_empty
      end

      it "gives the same answer again when the first one got lost" do
        allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
        url = start(bytes.bytesize)
        send_chunk(url, 0, bytes)
        finish(url)
        first = response.parsed_body
        finish(url)

        expect(response).to have_http_status(:created)
        expect(response.parsed_body).to eq(first)
        expect(library.books.count).to eq(1)
      end

      it "asks to wait while another request adds the same file" do
        url = start(bytes.bytesize)
        send_chunk(url, 0, bytes)
        cache.join(url.split("/").last).open("rb") do |file|
          file.flock(File::LOCK_EX)
          finish(url)
        end
        expect(response).to have_http_status(:locked)

        finish(url)
        expect(response).to have_http_status(:created)
      end

      it "keeps the file when adding it failed" do
        url = start(bytes.bytesize)
        send_chunk(url, 0, bytes)
        allow(Book).to receive(:transaction).and_raise(ActiveRecord::StatementTimeout)
        begin
          finish(url)
        rescue ActiveRecord::StatementTimeout
          nil
        end
        allow(Book).to receive(:transaction).and_call_original
        finish(url)

        expect(response).to have_http_status(:created)
      end

      it "pauses analysis and indexing until the last file is in" do
        first = start(bytes.bytesize)
        other = start(10)
        expect(SolidQueue::Pause.pluck(:queue_name)).to match_array(UploadPause::QUEUES)

        send_chunk(first, 0, bytes)
        finish(first)
        expect(SolidQueue::Pause.count).to eq(2)

        send_chunk(other, 0, "not a book")
        finish(other, filename: "b.epub")
        expect(response).to have_http_status(:unprocessable_content)
        expect(SolidQueue::Pause.count).to eq(0)
      end

      it "resumes them once an interrupted upload received nothing for a while" do
        expect { start(10) }.to have_enqueued_job(UploadPauseJob)
        expect { UploadPauseJob.perform_now }.to have_enqueued_job(UploadPauseJob)
        expect(SolidQueue::Pause.count).to eq(2)

        travel_to(2.minutes.from_now) { expect { UploadPauseJob.perform_now }.not_to have_enqueued_job(UploadPauseJob) }
        expect(SolidQueue::Pause.count).to eq(0)
      end

      it "takes files while the queue database is busy" do
        allow(SolidQueue::Pause).to receive(:exists?).and_raise(ActiveRecord::StatementTimeout)
        start(10)
        expect(response).to have_http_status(:created)
      end

      it "refuses an incomplete file and keeps it for the next chunk" do
        url = start(bytes.bytesize)
        send_chunk(url, 0, bytes.byteslice(0, 100))
        finish(url)

        expect(response).to have_http_status(:unprocessable_content)
        expect(library.books).to be_empty
        expect(cache.children).not_to be_empty
      end

      it "refuses unknown ids, paths and oversized files" do
        [ "0" * 32, "../../secret" ].each do |id|
          post library_uploads_path(library, format: :json), params: { upload_id: id, filename: "a.epub" }, as: :json
          expect(response).to have_http_status(:unprocessable_content)
        end

        start(BookUpload.max_size + 1)
        expect(response).to have_http_status(:content_too_large)
      end

      it "purges uploads abandoned for a day" do
        url = start(10)
        travel_to(2.days.from_now) { ResumableUpload.expire! }

        send_chunk(url, 0, "x")
        expect(response).to have_http_status(:not_found)
      end
    end

    it "rate limits uploads" do
      121.times { post library_uploads_path(library, format: :json) }

      expect(response).to have_http_status(:too_many_requests)
    end
  end

  it "refuses chunks from guests and disabled users" do
    headers = { "Tus-Resumable" => "1.0.0", "Upload-Length" => "10" }
    user = create(:user)
    post "/uploads", headers: headers
    expect(response).to have_http_status(:unauthorized)

    sign_in_as(user)
    user.update_columns(disabled_at: Time.current)
    post "/uploads", headers: headers
    expect(response).to have_http_status(:unauthorized)
  end

  it "redirects guests to sign in" do
    create(:user)
    get new_library_upload_path(library)

    expect(response).to redirect_to(new_session_path)
  end
end
