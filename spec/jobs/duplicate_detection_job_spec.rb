require "rails_helper"

RSpec.describe DuplicateDetectionJob, :library_roots do
  let(:library) { create(:library) }

  def run(book) = described_class.perform_now(book.id)

  def with_author(book, name)
    book.book_authors.create!(author: Author.for_name(name))
    book.update!(title: book.title) # recompute duplicate_key
    book
  end

  it "creates a same_file group for identical checksums" do
    a = create(:book, library: library, checksum: "a" * 64)
    create(:book, library: library, checksum: "a" * 64)

    expect { run(a) }.to change(DuplicateGroup.same_file, :count).by(1)
  end

  it "creates nothing for a unique book" do
    expect { run(create(:book, library: library)) }.not_to change(DuplicateGroup, :count)
  end

  it "creates a same_book group for the same ISBN" do
    a = create(:book, library: library, isbn: "9780141439518", title: "Emma")
    create(:book, library: library, isbn: "9780141439518", title: "Other")

    expect { run(a) }.to change(DuplicateGroup.same_book.where(match_key: "isbn:9780141439518"), :count).by(1)
  end

  it "groups the same title and author without ISBN" do
    a = with_author(create(:book, library: library, title: "Pride and Prejudice"), "Jane Austen")
    with_author(create(:book, library: library, title: "Pride and Prejudice!"), "jane austen")

    expect { run(a) }.to change(DuplicateGroup.same_book, :count).by(1)
  end

  it "does not group volumes of a series with the same title" do
    a = create(:book, library: library, title: "Volume", series_position: 1)
    create(:book, library: library, title: "Volume", series_position: 2)

    expect { run(a) }.not_to change(DuplicateGroup, :count)
  end

  it "does not group editions with different ISBNs and the same title" do
    a = create(:book, library: library, title: "Dracula", isbn: "9780141439846")
    create(:book, library: library, title: "Dracula", isbn: "9780486411095")

    expect { run(a) }.not_to change(DuplicateGroup, :count)
  end

  it "groups by title when one side has no ISBN" do
    a = create(:book, library: library, title: "Dracula", isbn: "9780141439846")
    create(:book, library: library, title: "Dracula")

    expect { run(a) }.to change(DuplicateGroup, :count).by(1)
  end

  it "is idempotent" do
    a = create(:book, library: library, checksum: "a" * 64)
    create(:book, library: library, checksum: "a" * 64)
    run(a)

    expect { run(a) }.not_to change(DuplicateGroup, :count)
  end

  it "reopens a resolved group when a new member appears" do
    a = create(:book, library: library, checksum: "a" * 64)
    create(:book, library: library, checksum: "a" * 64)
    run(a)
    group = DuplicateGroup.sole
    group.ignore!(create(:user, :admin))
    travel 1.minute
    newcomer = create(:book, library: library, checksum: "a" * 64)

    run(newcomer)

    expect(group.reload).to be_resolution_open
  end

  it "prunes the group a book left" do
    a = create(:book, library: library, checksum: "a" * 64)
    b = create(:book, library: library, checksum: "a" * 64)
    run(a)

    expect { b.update!(checksum: "b" * 64) }.to have_enqueued_job(described_class).with(b.id, [ "a" * 64 ])
    described_class.perform_now(b.id, [ "a" * 64 ])

    expect(DuplicateGroup.count).to eq(0)
  end

  it "discards a missing book" do
    expect { described_class.perform_now(0) }.not_to raise_error
  end

  it "is enqueued when the checksum changes and after a successful analysis" do
    book = create(:book, library: library, format: "cbz")
    expect { book.update!(checksum: "f" * 64) }.to have_enqueued_job(described_class)
    allow(Extractors).to receive(:for).with("cbz").and_return(nil)
    expect { BookAnalysisJob.perform_now(book) }.to have_enqueued_job(described_class).with(book.id)
  end
end
