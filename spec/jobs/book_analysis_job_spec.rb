require "rails_helper"

RSpec.describe BookAnalysisJob, :library_roots do
  let(:book) { create(:book, library: create(:library)) }

  it "marks a book ready when no extractor exists" do
    described_class.perform_now(book)
    expect(book.reload).to be_ready
  end

  it "runs the extractor of the format when there is one" do
    extractor = Struct.new(:book) { def call = book.title = "Extracted" }
    stub_const("Extractors::Epub", extractor)

    described_class.perform_now(book)

    expect(book.reload).to have_attributes(title: "Extracted", status: "ready")
  end

  it "marks the book failed with the message when the extractor raises" do
    stub_const("Extractors::Epub", Class.new { def initialize(_book); end; def call = raise("bad zip") })

    expect { described_class.perform_now(book) }.not_to raise_error
    expect(book.reload).to have_attributes(status: "failed", error_message: "RuntimeError: bad zip")
  end

  it "retries transient busy errors" do
    stub_const("Extractors::Epub", Class.new { def initialize(_book); end; def call = raise(Errno::EBUSY) })

    described_class.perform_later(book)
    expect { perform_enqueued_jobs }.not_to raise_error
    expect(book.reload).not_to be_failed
  end

  it "retries a locked database instead of failing the book" do
    stub_const("Extractors::Epub", Class.new { def initialize(_book); end; def call = raise(ActiveRecord::StatementTimeout, "database is locked") })

    described_class.perform_later(book)
    expect { perform_enqueued_jobs }.not_to raise_error
    expect(book.reload).not_to be_failed
  end

  it "ignores missing books" do
    book.missing!
    described_class.perform_now(book)
    expect(book.reload).to be_missing
  end
end
