require "rails_helper"

RSpec.describe DatabaseBackupJob, :backup_root do
  self.use_transactional_tests = false

  before { FileBackup.delete_all }
  after { FileBackup.delete_all }

  def snapshots = backup_root.join("db").glob("snugread-*.sqlite3").sort

  it "writes a snapshot with the same data that passes integrity_check" do
    FileBackup.create!(original_path: "/x", backup_path: backup_root.join("y").to_s, checksum: "a" * 64,
                       file_size: 1, reason: "removed")

    target = described_class.perform_now

    expect(Pathname(target).basename.to_s).to match(/\Asnugread-test-\d{8}T\d{6}Z\.sqlite3\z/)
    copy = SQLite3::Database.new(target.to_s, readonly: true)
    expect(copy.execute("PRAGMA integrity_check")).to eq([ [ "ok" ] ])
    expect(copy.get_first_value("SELECT COUNT(*) FROM file_backups")).to eq(1)
    expect(target.stat.mode & 0o777).to eq(0o600)
    copy.close
  end

  it "uses a new name when run twice in the same second" do
    2.times { described_class.perform_now }
    expect(snapshots.size).to eq(2)
  end

  it "keeps the newest N snapshots only" do
    stub_const("ENV", ENV.to_h.merge("SNUGREAD_DB_BACKUP_KEEP" => "2"))
    dir = backup_root.join("db").tap { |d| d.mkpath }
    %w[20200101T000000Z 20200102T000000Z 20200103T000000Z].each { |ts| dir.join("snugread-test-#{ts}.sqlite3").write("old") }

    described_class.perform_now

    expect(snapshots.map { |f| f.basename.to_s[/\d{8}T/] }.first).to eq("20200103T")
    expect(snapshots.size).to eq(2)
  end

  it "never deletes the newest snapshot, even with KEEP=0" do
    stub_const("ENV", ENV.to_h.merge("SNUGREAD_DB_BACKUP_KEEP" => "0"))
    described_class.perform_now
    expect(snapshots.size).to eq(1)
  end

  it "deletes the copy and raises when the integrity check fails" do
    existing = backup_root.join("db").tap(&:mkpath).join("snugread-test-20200101T000000Z.sqlite3").tap { |f| f.write("old") }
    allow(SQLite3::Database).to receive(:new).and_wrap_original do |original, *args, **opts|
      original.call(*args, **opts).tap do |db|
        next unless opts[:readonly]

        db.define_singleton_method(:execute) { |sql, *rest| sql == "PRAGMA integrity_check" ? [ [ "row 1 corrupt" ] ] : super(sql, *rest) }
      end
    end

    expect { described_class.perform_now }.to raise_error(DatabaseBackupJob::IntegrityError)
    expect(snapshots).to eq([ existing ])
  end

  it "restores following docs/backups.md: snapshot copied over a database file stays readable" do
    FileBackup.create!(original_path: "/x", backup_path: backup_root.join("y").to_s, checksum: "a" * 64,
                       file_size: 1, reason: "removed")
    snapshot = described_class.perform_now
    restored = tmp_dir.join("production.sqlite3")
    FileUtils.cp(snapshot, restored)

    db = SQLite3::Database.new(restored.to_s)
    expect(db.get_first_value("SELECT original_path FROM file_backups")).to eq("/x")
    db.close
  end
end
