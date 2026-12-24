require "rails_helper"

RSpec.describe BookDigestBackfillJob, :backup_root, :library_roots do
  it "adds the digests of the file and of its backups, once" do
    book = koreader_book(create(:library), "a.pdf")
    backup = FileBackups.root.join("original.pdf").tap { it.dirname.mkpath }
    backup.write("original")
    FileBackup.create!(book:, reason: "write_back", original_path: book.absolute_path, backup_path: backup.to_s, checksum: "a" * 64, file_size: 8)
    book.book_digests.delete_all

    2.times { described_class.perform_now }
    expect(book.book_digests.reload.pluck(:kind, :digest)).to contain_exactly([ "name", BookDigest.of_name("a.pdf") ], [ "file", BookDigest.of_file(book.absolute_path) ],
      [ "file", OpenSSL::Digest::MD5.hexdigest("original") ])
  end
end
