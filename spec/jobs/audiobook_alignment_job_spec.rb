require "rails_helper"

RSpec.describe AudiobookAlignmentJob, :library_roots do
  include ActiveJob::TestHelper

  let(:url) { "http://whisper.example.com:8000/v1/audio/transcriptions" }
  let(:book) { started_book }
  let(:audiobook) do
    file = m4b(Pathname(book.library.path).join("emma.m4b"), chapters: { "Chapter 1" => 20, "Chapter 2" => 20 })
    create(:audiobook, book:, library: book.library, relative_path: "emma.m4b", duration: 40.0, tracks: [ { "path" => "emma.m4b", "size" => file.size, "duration" => 40.0 } ])
  end
  # Heard in the first and in the second half.
  let(:halves) { [ StartedBooks::NOVEL["Chapter 1"].join(" "), StartedBooks::NOVEL["Chapter 2"].join(" ") ] }

  before do
    stub_const("AudiobookAlignmentJob::PIECE", 20.0)
    ENV["SNUGREAD_TRANSCRIBE_URL"] = "http://whisper.example.com:8000"
    Setting.instance.update!(transcription: true)
    audiobook
  end

  after { ENV.delete("SNUGREAD_TRANSCRIBE_URL") }

  def stub_server(*texts)
    answers = texts.map { |text| { status: 200, body: { segments: [ { start: 0, end: 20, text: } ] }.to_json } }
    stub_request(:post, url).to_return(*answers)
  end

  def align = perform_enqueued_jobs(only: described_class) { AudiobookAlignment.start(audiobook) }.then { audiobook.reload.alignment }

  it "sends a few minutes at a time, without any name, and keeps only times" do
    stub_server(*halves)
    alignment = align

    expect(alignment).to have_attributes(status: "done", listened: 40.0, attempts: 0)
    expect(alignment.sentences.size).to be >= 6
    expect(alignment.sentences.map(&:first)).to eq(alignment.sentences.map(&:first).sort)
    expect(alignment.sentences.map(&:second)).to eq(alignment.sentences.map(&:second).sort)
    expect(alignment.attributes.to_json).not_to match(/Darcy|Bennet/)
    expect(WebMock).to(have_requested(:post, url).twice.with do |request|
      request.body.include?("verbose_json") && request.body.include?("filename=\"audio.m4a\"") && !request.body.match?(/emma|Pride/i) && !request.body.include?("Netherfield")
    end)
  end

  it "stops when asked and goes on from there" do
    stub_server(*halves)
    AudiobookAlignment.start(audiobook)
    perform_enqueued_jobs(only: described_class, at: Time.current)
    audiobook.reload.alignment.stop
    perform_enqueued_jobs(only: described_class)
    expect(audiobook.alignment.reload).to have_attributes(status: "stopped", listened: 20.0)
    expect(WebMock).to have_requested(:post, url).once

    expect(align).to have_attributes(status: "done", listened: 40.0)
    expect(WebMock).to have_requested(:post, url).twice
  end

  it "sends nothing without the yes of the admin, nor to another server than the one they allowed" do
    ENV["SNUGREAD_TRANSCRIBE_URL"] = "https://cloud.example.com/v1"
    expect(Setting.transcription?).to be(false)
    expect(align).to be_stopped
    expect(WebMock).not_to have_requested(:any, /example/)
  end

  it "tries again later when the server is down, then says so" do
    stub_request(:post, url).to_return(status: 503)
    AudiobookAlignment.start(audiobook)
    perform_enqueued_jobs(only: described_class, at: Time.current)
    expect(audiobook.reload.alignment).to have_attributes(status: "running", attempts: 1, retry_at: be_present)
    perform_enqueued_jobs(only: described_class) while enqueued_jobs.any? { _1["job_class"] == described_class.name }
    expect(audiobook.alignment.reload).to have_attributes(status: "failed", error_code: "unavailable")
    expect(WebMock).to have_requested(:post, url).times(4)
  end

  it "gives up on a server that does not give times, and on an audio that reads another text" do
    stub_request(:post, url).to_return(status: 200, body: { text: "hello" }.to_json)
    expect(align).to have_attributes(status: "failed", error_code: "refused")
    stub_server("Call me Ishmael. Some years ago, never mind how long precisely.")
    expect(align).to have_attributes(status: "failed", error_code: "no_match")
  end

  it "forgets the times when the text of the book changes" do
    stub_server(*halves)
    align
    SearchIndexJob.perform_now(book.id)
    expect(audiobook.reload.alignment).to be_present

    write_chapters(book.absolute_path, { "Chapter 1" => [ "Another text." ] }, book.title)
    book.update_columns(search_indexed_at: nil)
    perform_enqueued_jobs(only: AudiobookAnalysisJob) { SearchIndexJob.perform_now(book.id) }
    expect(audiobook.reload).to have_attributes(alignment: nil, places: [ [ 0.0, 0.0 ], [ 40.0, 1.0 ] ])
  end
end
