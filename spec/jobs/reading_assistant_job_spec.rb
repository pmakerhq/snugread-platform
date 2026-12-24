require "rails_helper"

RSpec.describe ReadingAssistantJob, :library_roots do
  include ActiveJob::TestHelper

  let(:user) { create(:user) }
  let(:other) { create(:user) }
  let(:book) { started_book(StartedBooks::LONG_NOVEL) }
  let(:spoilers) { StartedBooks::SPOILERS }

  def ask(reader = user, name: "") = perform_enqueued_jobs { AssistantRequest.ask(user: reader, book:, name:) }.reload
  def story(reader = user) = Books::StorySoFar.new(book: book.reload, user: reader)

  before { use_reading_assistant }

  describe "the story so far" do
    it "asks for one step at a time, each with the recap so far, and never sends what was not read" do
      read_until(user, book, 2, 1)
      expect(ask).to be_ready

      expect(sent_to_model.size).to eq(3)
      expect(sent_to_model.join).not_to match(spoilers)
      expect(sent_to_model.first).not_to include("<recap>")
      expect(sent_to_model.last(2)).to all(include("<recap>\nMr. Bennet and his lady talk.\n</recap>"))
      expect(sent_to_model.count { _1.include?("Netherfield") }).to eq(1)
      expect(sent_to_model.join).not_to include(book.title)
      expect(story).to have_attributes(summary: "Mr. Bennet and his lady talk.", complete?: true)
    end

    it "does not show, store or send on what the model knows of the rest of the book, or what the text orders" do
      stub_ollama({ "chapter" => "They walk by the river. Lydia elopes with Wickham. <img src=x onerror=alert(1)>", "story" => "Lydia elopes." })
      read_until(user, book, 1)
      ask

      expect(Recap.pluck(:chapter, :story)).to eq([ [ "They walk by the river.", nil ] ])
      expect(story.summary).to be_nil
    end

    it "shares the recaps of sections read to their end only" do
      read_until(user, book, 1, 1)
      ask
      expect(Recap.order(:id).pluck(:user_id)).to eq([ nil, user.id ])

      read_until(other, book, 1, 1)
      expect(story(other).progress).to eq([ 1, 2 ])
      expect { ask(other) }.to change(Recap, :count).by(1)
      expect(sent_to_model.size).to eq(2) # the second question is the same text, asked again for the other user
      expect(story(other)).to be_complete
    end

    it "gives a section to everyone once its reader finished it" do
      read_until(user, book, 1, 1)
      ask
      expect(story.progress).to eq([ 2, 2 ])
      read_until(user, book, 2)
      expect(story.progress).to eq([ 1, 2 ])
      ask

      expect(Recap.pluck(:user_id)).to eq([ nil, nil ])
      read_until(other, book, 2)
      expect(story(other)).to be_complete
    end

    it "shows nothing beyond the new position to someone who went back" do
      read_until(user, book, 2, 1)
      ask
      expect(story.progress).to eq([ 3, 3 ])

      read_until(user, book, 1)
      expect(story.progress).to eq([ 1, 1 ])
      read_until(user, book, 0)
      expect(story).to have_attributes(summary: nil, chapters: [])
    end

    it "drops the recaps when the text of the book changes, and keeps them when it does not" do
      read_until(user, book, 1)
      ask
      book.update_columns(file_mtime: 1.minute.from_now)
      expect { SearchIndexJob.perform_now(book.id) }.not_to change(Recap, :count)

      write_chapters(book.readable_path, StartedBooks::NOVEL, book.title)
      book.update_columns(file_mtime: 2.minutes.from_now)
      expect { SearchIndexJob.perform_now(book.id) }.to change(Recap, :count).to(0).and change(AssistantRequest, :count).to(0)
    end

    it "goes on after a passage with nothing to sum up, or that the model refuses" do
      read_until(user, book, 2, 1)
      stub_request(:post, AiIdentificationStubs::OLLAMA_URL).to_return do |request|
        content = { "chapter" => "They walk.", "story" => "They talk." }
        content = { "chapter" => "", "story" => "" } if request.body.include?("Netherfield")
        content = {} if request.body.include?("Darcy")
        { status: 200, body: { message: { content: content.to_json }, done_reason: "stop" }.to_json }
      end
      expect(ask).to be_ready
      expect(Recap.order(:id).pluck(:chapter, :story)).to eq([ [ nil, nil ], [ nil, nil ], [ "They walk.", "They talk." ] ])
    end

    it "gives up after three passages without any answer, and leaves nothing behind" do
      read_until(user, book, 2, 1)
      stub_ollama(nil)
      expect(ask).to be_failed
      expect(Recap.count).to eq(0)

      use_reading_assistant
      expect(ask).to be_ready
      expect(story).to be_complete
    end
  end

  describe "a character" do
    it "answers from the passages read only, and drops the answer when the user goes back" do
      stub_ollama({ "description" => "A proud man who danced once. He marries Elizabeth in London." })
      read_until(user, book, 1, 2)
      request = ask(name: "Mr. Darcy")

      expect(request).to have_attributes(status: "ready", answer: "A proud man who danced once.")
      expect(sent_to_model.join).to include("<name>Mr. Darcy</name>", "danced only once").and(satisfy { !_1.match?(/cordial|#{spoilers}/) })
      expect(request).to be_covered_by(Books::Characters.new(book:, user:).text)

      read_until(user, book, 1)
      expect(request).not_to be_covered_by(Books::Characters.new(book:, user:).text)
    end

    it "asks nothing about a name the reader has not met" do
      read_until(user, book, 1)
      expect(ask(name: "Wickham")).to have_attributes(status: "ready", answer: nil)
      expect(sent_to_model).to be_empty
    end
  end

  it "does the work once for two devices, and again when it was lost" do
    read_until(user, book, 1)
    expect { 2.times { AssistantRequest.ask(user:, book:) } }.to have_enqueued_job(described_class).once
    travel(AssistantRequest::LOST_AFTER + 1.minute) do
      expect { AssistantRequest.ask(user:, book:) }.to have_enqueued_job(described_class).once
    end
  end

  it "waits when the model cannot be reached, then says so" do
    read_until(user, book, 1)
    stub_ollama(status: 503)
    request = AssistantRequest.ask(user:, book:)
    freeze_time do
      described_class.perform_now(request)
      expect(request.reload).to have_attributes(status: "pending", attempts: 1, retry_at: 5.minutes.from_now)
      expect(described_class).to have_been_enqueued.with(request).at(5.minutes.from_now)
    end

    4.times { described_class.perform_now(request) }
    expect(request.reload).to be_unavailable
    expect(sent_to_model.size).to eq(1) # the others found it cooling down
  end

  it "stops when the admin turns the assistant off" do
    read_until(user, book, 1)
    request = AssistantRequest.ask(user:, book:)
    Setting.instance.update!(reading_assistant: false)
    described_class.perform_now(request)

    expect(AssistantRequest.count).to eq(0)
    expect(sent_to_model).to be_empty
  end

  it "never leaves a request waiting after an error" do
    read_until(user, book, 1)
    request = AssistantRequest.ask(user:, book:)
    allow(Recap).to receive(:keep!).and_raise(ArgumentError)
    described_class.perform_now(request)
    expect(request.reload).to be_failed
  end
end
