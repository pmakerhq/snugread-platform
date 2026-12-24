require "rails_helper"

RSpec.describe "The audiobook of a book", :library_roots do
  include ActiveJob::TestHelper

  let(:admin) { create(:user, :admin) }
  let(:member) { create(:user) }
  let(:book) { started_book }
  let(:file) { m4b(Pathname(book.library.path).join("Austen/pride.m4b"), title: "Pride and Prejudice", chapters: { "Chapter 1" => 20, "Chapter 2" => 20, "Chapter 3" => 20 }) }
  let(:audiobook) do
    create(:audiobook, library: book.library, relative_path: "Austen/pride.m4b", title: "Pride and Prejudice",
                       tracks: [ { "path" => "Austen/pride.m4b", "size" => file.size, "duration" => 60.0 } ])
  end

  def page = Nokogiri::HTML(response.body)
  def attach = perform_enqueued_jobs(only: AudiobookAnalysisJob) { audiobook.attach!(book) }

  describe "for an admin" do
    before { sign_in_as(admin) }

    it "offers the audiobooks without a book, likely ones first, and attaches one" do
      create(:audiobook, library: book.library, title: "Emma")
      audiobook
      get book_path(book)
      expect(response.body).to include(new_book_audiobook_path(book))

      get new_book_audiobook_path(book)
      expect(page.at("section[aria-labelledby=likely_heading]").text).to include("Pride and Prejudice").and include("Austen/")
      expect(page.at("section[aria-labelledby=all_heading]").text).to include("Emma")

      perform_enqueued_jobs(only: AudiobookAnalysisJob) { post book_audiobook_path(book, audiobook_id: audiobook.id) }
      expect(response).to redirect_to(book_path(book))
      expect(audiobook.reload).to have_attributes(book:, playable?: true)
      get book_path(book)
      expect(response.body).to include(book_reader_path(book, listen: true), "give or take a page")
    end

    it "finds one by its folder, and takes the words typed as they are" do
      audiobook
      get new_book_audiobook_path(book, q: "austen pride")
      expect(page.at("section[aria-labelledby=all_heading]").text).to include("Pride and Prejudice")
      get new_book_audiobook_path(book, q: "100%_")
      expect(response.body).to include("No audiobook matches")
    end

    it "replaces the audiobook of the book, and detaches it, without touching the files" do
      attach
      bytes = file.binread
      other = create(:audiobook, library: book.library)
      post book_audiobook_path(book, audiobook_id: other.id)
      expect([ audiobook.reload.book, other.reload.book ]).to eq([ nil, book ])
      delete book_audiobook_path(book)
      expect(other.reload.book).to be_nil
      expect(file.binread).to eq(bytes)
    end

    it "refuses the audiobook of another book, and a book without flowing text" do
      attach
      post book_audiobook_path(create(:book, library: book.library), audiobook_id: audiobook.id)
      expect(response).to have_http_status(:not_found)
      pdf = create(:book, library: book.library, format: "pdf", relative_path: "a.pdf")
      expect { create(:audiobook, library: book.library).attach!(pdf) }.to raise_error(ActiveRecord::RecordInvalid)
      get new_book_audiobook_path(pdf)
      expect(response).to redirect_to(book_path(pdf))
    end

    it "matches the sentences only with the server the admin allowed" do
      attach
      post book_audiobook_alignment_path(book)
      expect(response).to have_http_status(:unprocessable_content)
      expect(AudiobookAlignment.count).to eq(0)

      stub_const("ENV", ENV.to_h.merge("SNUGREAD_TRANSCRIBE_URL" => "http://whisper.example.com:8000"))
      Setting.instance.update!(transcription: true)
      get book_path(book)
      expect(page.at("section[aria-labelledby=audiobook-heading]").text).to include("Sends the audio to whisper.example.com:8000", "from 1 min to 1 min")
      expect { post book_audiobook_alignment_path(book) }.to have_enqueued_job(AudiobookAlignmentJob).once
      expect { post book_audiobook_alignment_path(book) }.not_to have_enqueued_job(AudiobookAlignmentJob)
      delete book_audiobook_alignment_path(book)
      expect(audiobook.reload.alignment).to be_stopped
    end
  end

  describe "for a member" do
    before do
      attach
      sign_in_as(member)
    end

    it "gives the player its data, once" do
      get book_audiobook_path(book), as: :json
      body = response.parsed_body
      expect(body).to include("title" => "Pride and Prejudice", "status" => "ready", "precision" => "estimate", "duration" => 60.0, "sentences" => [], "alignment" => nil)
      expect(body["places"].size).to eq(4)
      expect(body["tracks"].sole["url"]).to start_with(book_audiobook_track_path(book, 0))
      get book_audiobook_path(book), headers: { "If-None-Match" => response.headers["ETag"], "Accept" => "application/json" }
      expect(response).to have_http_status(:not_modified)
    end

    it "sends the audio in ranges, and only that file" do
      get book_audiobook_track_path(book, 0), headers: { "Range" => "bytes=0-99" }
      expect(response).to have_http_status(:partial_content)
      expect(response.headers).to include("Content-Type" => "audio/mp4", "Content-Range" => "bytes 0-99/#{file.size}")
      expect(response.body.b).to eq(file.binread(100))

      [ 1, -1 ].each { |number| get("/books/#{book.id}/audiobook/tracks/#{number}") && expect(response).to(have_http_status(:not_found)) }
      audiobook.update!(tracks: [ { "path" => "../../secret.mp3", "size" => 1, "duration" => 1 } ])
      File.write(File.join(book.library.path, "../../secret.mp3"), "x")
      get book_audiobook_track_path(book, 0)
      expect(response).to have_http_status(:not_found)
    end

    it "keeps the choice and the matching for admins" do
      get book_path(book)
      expect(page.at("section[aria-labelledby=audiobook-heading]").css("form, button, a")).to be_empty
      get new_book_audiobook_path(book)
      expect(response).to have_http_status(:forbidden)
      [ -> { post book_audiobook_path(book, audiobook_id: audiobook.id) }, -> { delete book_audiobook_path(book) },
        -> { post book_audiobook_alignment_path(book) }, -> { delete book_audiobook_alignment_path(book) } ].each do |request|
        request.call
        expect(response).to have_http_status(:forbidden)
      end
      expect(audiobook.reload.book).to eq(book)
    end

    it "answers nothing without an audiobook, for a removed book, or signed out" do
      other = create(:book, library: book.library, status: "ready")
      get book_audiobook_path(other), as: :json
      expect(response).to have_http_status(:not_found)
      book.update!(removed_at: Time.current)
      get book_audiobook_track_path(book, 0)
      expect(response).to have_http_status(:not_found)
      delete session_path
      get book_audiobook_track_path(book, 0)
      expect(response).to redirect_to(new_session_path)
    end
  end
end
