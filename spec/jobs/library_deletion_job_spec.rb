require "rails_helper"

RSpec.describe LibraryDeletionJob, :library_roots do
  it "deletes each book in its own transaction, then the library", :aggregate_failures do
    library = create(:library)
    create_list(:book, 2, library: library)
    left = []
    allow(BookSearchEntry).to receive(:delete_for) { left << library.books.count } # runs after each commit

    described_class.perform_now(library)

    expect(left).to eq([ 1, 0 ])
    expect(Library.exists?(library.id)).to be(false)
    expect(Deletion.where(record_type: "Book").count).to eq(2)
  end
end
