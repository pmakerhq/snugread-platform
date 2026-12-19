require "rails_helper"

RSpec.describe FileBackups, :backup_root do
  let(:library) { tmp_dir.join("library").tap(&:mkpath) }
  let(:book) { library.join("pg1342.epub").tap { |f| f.binwrite("original content") } }

  describe ".protect!" do
    it "keeps a verified copy, swaps the new content in atomically and records it" do
      record = described_class.protect!(book, reason: "write_back", details: { "field" => "title" }) do |tmp|
        File.binwrite(tmp, "new content")
      end

      expect(book.read).to eq("new content")
      backup = Pathname(record.backup_path)
      expect(backup.read).to eq("original content")
      expect(backup.to_s).to start_with(backup_root.join("files").to_s)
      expect(record).to have_attributes(reason: "write_back", original_path: book.to_s, details: { "field" => "title" },
                                        checksum: Digest::SHA256.hexdigest("original content"), file_size: 16)
      expect(library.children.map { |c| c.basename.to_s }).to eq([ "pg1342.epub" ])
      expect(backup.stat.mode & 0o777).to eq(0o600)
      expect(backup.dirname.stat.mode & 0o777).to eq(0o700)
    end

    it "leaves the original untouched, removes the temp file and keeps the backup when the block raises" do
      tmp_path = nil
      expect do
        described_class.protect!(book, reason: "repair") do |tmp|
          tmp_path = tmp
          File.binwrite(tmp, "half")
          raise "boom"
        end
      end.to raise_error("boom")

      expect(book.read).to eq("original content")
      expect(File.exist?(tmp_path)).to be(false)
      expect(FileBackup.count).to eq(1)
    end

    it "aborts when the original changed while the block ran" do
      expect do
        described_class.protect!(book, reason: "write_back") do |tmp|
          File.binwrite(tmp, "new")
          book.binwrite("changed elsewhere")
        end
      end.to raise_error(FileBackups::Error, /changed/)

      expect(book.read).to eq("changed elsewhere")
    end

    it "aborts when the block writes no temp file" do
      expect { described_class.protect!(book, reason: "write_back") { |_tmp| } }.to raise_error(SystemCallError)
      expect(book.read).to eq("original content")
    end

    it "creates distinct backups for two modifications in a row" do
      2.times { |i| described_class.protect!(book, reason: "write_back") { |tmp| File.binwrite(tmp, "v#{i}") } }

      paths = FileBackup.pluck(:backup_path)
      expect(paths.uniq.size).to eq(2)
      expect(paths.map { |p| File.read(p) }).to eq([ "original content", "v0" ])
    end

    it "does not modify anything when the backup copy fails" do
      allow(FileUtils).to receive(:cp).and_raise(Errno::ENOSPC)

      expect { described_class.protect!(book, reason: "write_back") { |_| raise "not reached" } }
        .to raise_error(Errno::ENOSPC)
      expect(book.read).to eq("original content")
      expect(FileBackup.count).to eq(0)
      expect(backup_root.join("files").glob("*/*/*")).to be_empty
    end

    it "rejects an unknown reason and a relative path" do
      expect { described_class.protect!(book, reason: "nope") { |_| } }.to raise_error(ArgumentError)
      expect { described_class.protect!("pg.epub", reason: "repair") { |_| } }.to raise_error(ArgumentError)
    end
  end

  describe ".stash!" do
    it "moves the file into the backup area" do
      record = described_class.stash!(book)

      expect(book).not_to exist
      expect(Pathname(record.backup_path).read).to eq("original content")
      expect(record.reason).to eq("removed")
    end

    it "falls back to copy, verify and delete across filesystems" do
      allow(File).to receive(:rename).and_raise(Errno::EXDEV)

      record = described_class.stash!(book)

      expect(book).not_to exist
      expect(Pathname(record.backup_path).read).to eq("original content")
    end
  end

  describe ".restore!" do
    let!(:record) { described_class.stash!(book) }

    it "restores to the original path when free" do
      expect(described_class.restore!(record)).to eq(book)
      expect(book.read).to eq("original content")
      expect(record.reload.restored_at).to be_present
    end

    it "never overwrites an existing file" do
      book.binwrite("newer file")

      restored = described_class.restore!(record)

      expect(restored.basename.to_s).to eq("pg1342 (restored).epub")
      expect(book.read).to eq("newer file")
      expect(restored.read).to eq("original content")
      expect(described_class.restore!(record).basename.to_s).to eq("pg1342 (restored 2).epub")
    end
  end
end
