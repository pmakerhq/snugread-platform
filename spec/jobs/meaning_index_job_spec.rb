require "rails_helper"

RSpec.describe MeaningIndexJob, :library_roots do
  let(:user) { create(:user) }
  let(:other) { create(:user) }
  let!(:book) { started_book(StartedBooks::LONG_NOVEL, description: "Five sisters look for a husband.") }
  let(:meaning) { BookMeaning.find_by(book:) }

  before { use_embeddings }

  def passages = meaning.vectors.passage.order(:text_offset).pluck(:section)

  it "reads what a book is about and how it begins, once" do
    2.times { read_meanings }

    expect(meaning.vectors.pluck(:kind)).to contain_exactly("about", "opening")
    expect(embedded_texts).to include(a_string_including("Pride and Prejudice", "Five sisters"), a_string_starting_with("They walked by the river"))
    expect(a_request(:post, EmbeddingStubs::EMBED_URL)).to have_been_made.once
  end

  it "never sends text that nobody has read" do
    read_until(user, book, 2, 1)
    read_meanings

    expect(passages.uniq).to eq([ 0, 1 ])
    expect(embedded_texts.join).to include("Everybody hoped")
    expect(embedded_texts.join).not_to match(StartedBooks::SPOILERS)
  end

  it "goes on from where the reader who is furthest was, without reading a page twice" do
    read_until(user, book, 1)
    read_meanings
    read_until(other, book, 2)
    read_meanings
    finish(other, book)
    read_meanings

    expect(passages.uniq).to eq([ 0, 1, 2 ])
    expect(passages.size).to eq(meaning.vectors.passage.distinct.count(:text_offset))
    expect(embedded_texts.grep(/Everybody hoped/).size).to eq(1)
    expect(meaning.reload.sections_read).to eq(3)
  end

  it "reads a long chapter in several calls" do
    stub_const("MeaningIndexJob::PASSAGES", 1)
    finish(user, book)
    read_meanings

    expect(passages.tally.values).to all(be > 1)
  end

  it "stops after a while and queues itself again" do
    started_book(title: "Emma")
    stub_const("MeaningIndexJob::BOOKS", 1)
    stub_const("MeaningIndexJob::RUN", 0.seconds)

    expect { read_meanings }.to have_enqueued_job(described_class)
    expect(BookMeaning.count).to eq(1)
    expect { read_meanings }.to have_enqueued_job(described_class)
    expect { read_meanings }.not_to have_enqueued_job(described_class)
    expect(BookMeaning.count).to eq(2)
  end

  it "reads everything again with another model" do
    read_meanings
    ENV["OLLAMA_EMBED_MODEL"] = "other"
    read_meanings

    expect(BookMeaning.pluck(:book_id, :embed_model)).to eq([ [ book.id, "other" ] ])
  end

  it "tries again later when Ollama does not answer, and says why until it does" do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    stub_request(:post, EmbeddingStubs::EMBED_URL).to_return(status: 404, body: "{}")
    expect { described_class.perform_now }.to have_enqueued_job(described_class).at(a_value_within(3.minutes).of(10.minutes.from_now))
    expect(described_class.problem).to eq("unknown_model")

    stub_request(:post, EmbeddingStubs::EMBED_URL).to_timeout
    described_class.perform_now
    expect(described_class.problem).to eq("unreachable")

    stub_embeddings
    read_meanings
    expect(described_class.problem).to be_nil
  end

  it "does nothing while the reading assistant is off or no model is set" do
    Setting.instance.update!(reading_assistant: false)
    expect { described_class.wake }.not_to have_enqueued_job(described_class)
    described_class.perform_now
    expect { Setting.instance.update!(reading_assistant: true) }.to have_enqueued_job(described_class)

    ENV.delete("OLLAMA_EMBED_MODEL")
    expect { described_class.wake }.not_to have_enqueued_job(described_class)
    described_class.perform_now
    expect(BookMeaning.count).to eq(0)
  end

  it "waits in the queue only once" do
    solid_queue_job(described_class.new)
    expect { described_class.wake }.not_to have_enqueued_job(described_class)
  end

  it "starts again when the text or the metadata of a book change, and forgets a book that left" do
    read_meanings
    expect { SearchIndexJob.perform_now(book.id) }.not_to change(BookMeaning, :count)

    book.update!(description: "Another one.")
    SearchIndexJob.perform_now(book.id)
    expect(BookMeaning.count).to eq(0)
    expect(described_class).to have_been_enqueued.at_least(:once)

    read_meanings
    write_chapters(book.absolute_path, { "Chapter 1" => [ "Nothing is left of it." ] }, "Pride and Prejudice")
    book.update_columns(file_mtime: 1.minute.from_now)
    SearchIndexJob.perform_now(book.id)
    expect(BookMeaning.count).to eq(0)

    read_meanings
    book.update_columns(removed_at: Time.current)
    SearchIndexJob.perform_now(book.id)
    expect(MeaningVector.count).to eq(0)
  end
end
