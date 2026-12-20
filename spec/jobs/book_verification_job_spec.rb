require "rails_helper"

RSpec.describe BookVerificationJob, :backup_root, :library_roots do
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

  it "refreshes the verified badge from the file" do
    expect { described_class.perform_now(book) }.to change { book.reload.verified? }.from(false).to(true)
  end
end
