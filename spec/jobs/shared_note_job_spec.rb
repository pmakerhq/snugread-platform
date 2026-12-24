require "rails_helper"

RSpec.describe SharedNoteJob, :library_roots do
  let(:book) { novel(create(:library)) }
  let(:author) { create(:user, name: "Camille") }
  let(:ahead) { create(:user) }
  let(:behind) { create(:user) }

  before do
    create(:user) # never opened the book
    read_to(ahead, book, "three")
    read_to(behind, book, "one")
    clear_enqueued_jobs
    allow(ReadingTogether).to receive(:refresh)
  end

  include ActiveJob::TestHelper

  it "refreshes the readers who have read past the note, and gives nobody else a hint" do
    note = perform_enqueued_jobs { note_on(author, book, "two", "Delta") }
    expect(ReadingTogether).to have_received(:refresh).with([ ahead ]).once
    perform_enqueued_jobs { note.destroy! }
    expect(ReadingTogether).to have_received(:refresh).with([ ahead ]).twice
  end

  it "does not run for a private note" do
    note = note_on(author, book, "two", "Delta", shared: false)
    note.update!(note: "Changed")
    note.destroy!
    expect(described_class).not_to have_been_enqueued
  end

  it "keeps the passage out of the logs and off the Activity page" do
    expect(described_class.log_arguments?).to be(false)
    expect(BackgroundJob::HIDDEN).to include(described_class.name)
  end
end
