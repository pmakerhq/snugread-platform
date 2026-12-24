require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 audiobooks", :library_roots do
  include ActiveJob::TestHelper

  let(:user) { create(:user, :admin) }
  let(:plaintext) { ApiToken.generate(user:, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:book) { started_book }
  let(:book_id) { book.id }
  let(:audiobook) do
    file = m4b(Pathname(book.library.path).join("pride.m4b"), chapters: { "Chapter 1" => 20, "Chapter 2" => 30, "Chapter 3" => 10 })
    create(:audiobook, library: book.library, relative_path: "pride.m4b", tracks: [ { "path" => "pride.m4b", "size" => file.size, "duration" => 60.0 } ])
  end

  before { perform_enqueued_jobs(only: AudiobookAnalysisJob) { audiobook.attach!(book) } }

  def self.refusals(admin: true)
    response "401", "missing or invalid token" do
      schema "$ref" => "#/components/schemas/ApiError"
      let(:Authorization) { "Bearer nope" }
      run_test!
    end

    response "403", "admins only" do
      schema "$ref" => "#/components/schemas/ApiError"
      let(:user) { create(:user) }
      run_test!
    end if admin
  end

  path "/api/v1/books/{book_id}/audiobook" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }

    get "Read the audiobook of a book" do
      operationId "getAudiobook"
      tags "Audiobooks"
      description <<~TEXT
        The audio files to play and where each moment is in the text, so that a player follows the page and the page follows the player.
        Find the place of a time between the two nearest entries of `places` and `sentences` together, and the other way round. The book
        says whether it has an audiobook (`audiobook_url`). An EPUB with its own narration (Media Overlays) needs nothing from here.
        To keep one position for both, save the locator of the page with the time in `locations.fragments`, as `t=81.5`.
      TEXT
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the audiobook" do
        schema "$ref" => "#/components/schemas/Audiobook"
        let(:user) { create(:user) }
        before do
          sentence = [ 21.5, 0.4, 0.45 ]
          AudiobookAlignment.create!(audiobook:, book:, status: :running, listened: 30, seconds_spent: 3, sentences: [ sentence ])
        end

        run_test! do |response|
          body = response.parsed_body
          expect(body).to include("status" => "ready", "precision" => "sentence", "sentences" => [ [ 21.5, 0.4, 0.45 ] ])
          expect(body["alignment"]).to eq("status" => "running", "share" => 0.5, "seconds_left" => 3, "error" => nil)
          expect(body["tracks"].sole).to include("url" => start_with(api_v1_book_audiobook_track_url(book, 0)), "content_type" => "audio/mp4")
          expect(body["places"]).to eq(body["places"].sort)
        end
      end

      response "404", "no audiobook, or unknown book" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { audiobook.detach! }

        run_test!
      end

      refusals admin: false
    end

    put "Attach an audiobook" do
      operationId "attachAudiobook"
      tags "Audiobooks"
      description "Replaces the audiobook the book had. Its places follow within seconds: read it again until `places` is not empty. Files are never changed. Admins only."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: {
        type: :object, required: %w[ audiobook_id ], properties: { audiobook_id: { type: :integer, format: :int64, description: "From `listUnattachedAudiobooks`" } }
      }
      let(:other) { create(:audiobook, library: book.library) }
      let(:payload) { { audiobook_id: other.id } }

      response "200", "attached" do
        schema "$ref" => "#/components/schemas/Audiobook"
        run_test! { expect([ audiobook.reload.book, other.reload.book ]).to eq([ nil, book ]) }
      end

      response "404", "unknown audiobook, or it has another book" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { other.update!(book: create(:book, library: book.library)) }

        run_test!
      end

      response "422", "a book without flowing text" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { create(:book, library: book.library, format: "pdf", relative_path: "a.pdf", status: "ready").id }
        run_test!
      end

      refusals
    end

    delete "Detach the audiobook" do
      operationId "detachAudiobook"
      tags "Audiobooks"
      description "The files stay. What was found by the transcription server is dropped. Admins only."
      security [ { bearer: [] } ]

      response "204", "detached" do
        run_test! { expect(audiobook.reload.book).to be_nil }
      end

      refusals
    end
  end

  path "/api/v1/books/{book_id}/audiobook/tracks/{number}" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }
    parameter name: :number, in: :path, schema: { type: :integer }, description: "From 0, in the order of `tracks`"
    let(:number) { 0 }

    get "Download or stream an audio file" do
      operationId "getAudiobookTrack"
      tags "Audiobooks"
      description "The file as it is in the library. Rate limited to 1200 per minute."
      produces "audio/mp4", "audio/mpeg"
      security [ { bearer: [] } ]
      parameter name: :Range, in: :header, required: false, schema: { type: :string }

      response "200", "the file" do
        run_test! { |response| expect(response.headers).to include("Accept-Ranges" => "bytes", "Content-Type" => "audio/mp4") }
      end

      response "206", "a part of it" do
        let(:Range) { "bytes=10-19" }
        run_test! { |response| expect(response.body.bytesize).to eq(10) }
      end

      response "404", "no such file" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:number) { 7 }
        run_test!
      end

      refusals admin: false
    end
  end

  path "/api/v1/books/{book_id}/audiobook/alignment" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }

    post "Match the audiobook sentence by sentence" do
      operationId "startAudiobookAlignment"
      tags "Audiobooks"
      description <<~TEXT
        Sends the audio, a few minutes at a time, to the transcription server configured and allowed in the settings. It goes on in the
        background, for minutes or hours: read `alignment` of the audiobook now and then. Goes on where it stopped. Admins only.
      TEXT
      produces "application/json"
      security [ { bearer: [] } ]

      response "202", "started, or already running" do
        schema "$ref" => "#/components/schemas/Audiobook"
        before do
          stub_const("ENV", ENV.to_h.merge("SNUGREAD_TRANSCRIBE_URL" => "http://whisper.example.com/v1"))
          Setting.instance.update!(transcription: true)
        end

        run_test! do |response|
          expect(response.parsed_body["alignment"]).to include("status" => "running", "share" => 0.0, "seconds_left" => nil)
          expect(AudiobookAlignmentJob).to have_been_enqueued.with(book)
          expect(response.body).not_to include("whisper.example.com")
        end
      end

      response "422", "no transcription server is configured and allowed" do
        schema "$ref" => "#/components/schemas/ApiError"
        run_test!
      end

      refusals
    end

    delete "Stop matching" do
      operationId "stopAudiobookAlignment"
      tags "Audiobooks"
      description "The sentences already found are kept. Admins only."
      security [ { bearer: [] } ]

      response "204", "stopped" do
        before { AudiobookAlignment.create!(audiobook:, book:, status: :running) }

        run_test! { expect(audiobook.reload.alignment).to be_stopped }
      end

      refusals
    end
  end

  path "/api/v1/admin/audiobooks" do
    get "List the audiobooks without a book" do
      operationId "listUnattachedAudiobooks"
      tags "Audiobooks"
      description "M4B files and folders of MP3 files found in the libraries that no book has yet. Admins only."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :q, in: :query, required: false, schema: { type: :string }, description: "Words of the title, the author or the path"
      parameter name: :cursor, in: :query, required: false, schema: { type: :string }
      parameter name: :per_page, in: :query, required: false, schema: { type: :integer }

      response "200", "the audiobooks" do
        schema "$ref" => "#/components/schemas/UnattachedAudiobookPage"
        let(:q) { "persuasion" }
        before { [ "Persuasion", "Emma" ].each { create(:audiobook, library: book.library, title: _1) } }

        run_test! { |response| expect(response.parsed_body["data"].map { _1["title"] }).to eq([ "Persuasion" ]) }
      end

      refusals
    end
  end
end
