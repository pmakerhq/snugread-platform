require "rails_helper"

RSpec.describe Books::Verification, :backup_root, :library_roots do
  let(:library) { create(:library) }
  let(:relative) { BookLayout.relative_path(format: "epub", title: "Emma", author: "Jane Austen") }
  let(:path) { Pathname(library.path).join(relative) }
  let(:book) do
    sample_books.epub(path, title: "Emma", author: "Jane Austen")
    create(:book, library:, relative_path: relative, status: "ready", checksum: Digest::SHA256.file(path).hexdigest,
                  file_size: path.size, file_mtime: path.mtime).tap do |book|
      book.assign_metadata(Extractors::Result.new(title: "Emma", authors: [ { name: "Jane Austen", role: "author" } ]), source: "bnf")
    end
  end

  def refreshed = described_class.refresh(book).then { book.reload }

  it "verifies a book confirmed by a catalogue, written in its file, at its layout path" do
    expect(refreshed).to be_verified
  end

  it "does not verify guessed metadata, a waiting suggestion, a file that differs or one out of place" do
    book.update!(metadata_sources: book.metadata_sources.merge("authors" => "ai"))
    expect(refreshed).not_to be_verified

    book.update!(metadata_sources: book.metadata_sources.merge("authors" => "bnf"), ai_suggestion: { "title" => "Emma" })
    expect(refreshed).not_to be_verified

    book.update!(ai_suggestion: nil, publisher: "Not in the file", metadata_sources: book.metadata_sources.merge("publisher" => "bnf"))
    expect(refreshed).not_to be_verified

    book.update!(publisher: nil, metadata_sources: book.metadata_sources.except("publisher"), relative_path: "elsewhere.epub")
    FileUtils.mv(path, Pathname(library.path).join("elsewhere.epub"))
    expect(refreshed).not_to be_verified
  end

  it "never verifies a book of a read-only library" do
    Library.where(id: book.library_id).update_all(kind: "external", writable: false)
    expect(refreshed).not_to be_verified
  end
end
