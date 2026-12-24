require "rails_helper"

# == Schema Information
#
# Table name: book_digests
#
#  id         :integer          not null, primary key
#  digest     :string(32)       not null
#  kind       :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  book_id    :integer          not null
#
# Indexes
#
#  index_book_digests_on_book_id_and_kind_and_digest  (book_id,kind,digest) UNIQUE
#  index_book_digests_on_digest                       (digest)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#
RSpec.describe BookDigest, :library_roots do
  let(:library) { create(:library) }
  let(:user) { create(:user) }

  def file(bytes) = roots_dir.join("sample").tap { it.binwrite(bytes) }

  describe ".of_file" do
    # Checked against partial_md5_checksum of KOReader v2026.07.1.
    it "hashes 1 KB at 0, 1 KB, 4 KB, 16 KB..., as KOReader does" do
      bytes = Random.new(1).bytes(20_000)
      sampled = [ 0, 1024, 4096, 16_384 ].map { bytes.byteslice(it, 1024) }.join
      expect(described_class.of_file(file(bytes))).to eq(OpenSSL::Digest::MD5.hexdigest(sampled))
    end

    it "takes what there is of a short file" do
      expect(described_class.of_file(file("short"))).to eq(OpenSSL::Digest::MD5.hexdigest("short"))
    end
  end

  describe "at import" do
    it "records the file and its name, and keeps the earlier ones when the file changes or moves" do
      book = koreader_book(library, "Old name.pdf")
      before = book.book_digests.pluck(:digest)
      expect(before).to contain_exactly(OpenSSL::Digest::MD5.hexdigest("content of Old name.pdf"), OpenSSL::Digest::MD5.hexdigest("Old name.pdf"))

      Pathname(library.path).join("New name.pdf").binwrite("rewritten")
      book.update!(relative_path: "New name.pdf", checksum: Digest::SHA256.hexdigest("rewritten"))
      expect(book.book_digests.reload.pluck(:digest)).to match_array(before + [ OpenSSL::Digest::MD5.hexdigest("rewritten"), OpenSSL::Digest::MD5.hexdigest("New name.pdf") ])
      expect(before.map { described_class.book_for(user, it) }).to all(eq(book))
    end

    it "keeps the name of a file it cannot read" do
      book = create(:book, library:, relative_path: "gone.epub")
      expect(book.book_digests.map(&:kind)).to eq([ "name" ])
    end
  end

  describe ".book_for" do
    it "prefers the copy the user reads" do
      copies = %w[ a/book.pdf b/book.pdf ].map { |name| Pathname(library.path).join(name).tap { it.dirname.mkpath }.write("same") && koreader_book(library, name) }
      digest = described_class.of_file(copies.last.absolute_path)
      create(:reading_progress, user:, book: copies.first)
      expect(described_class.book_for(user, digest)).to eq(copies.first)
      expect(described_class.book_for(create(:user), digest)).to be_in(copies)
    end

    it "matches nothing for a name two different books share" do
      koreader_book(library, "a/Volume 1.pdf")
      book = koreader_book(library, "b/Volume 1.pdf")
      expect(described_class.book_for(user, described_class.of_name("Volume 1.pdf"))).to be_nil
      expect(described_class.book_for(user, described_class.of_file(book.absolute_path))).to eq(book)
    end

    it "ignores removed books" do
      book = koreader_book(library, "a.pdf")
      book.update!(removed_at: Time.current)
      expect(described_class.book_for(user, described_class.of_name("a.pdf"))).to be_nil
    end
  end
end
