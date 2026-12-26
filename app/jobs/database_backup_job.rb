require "sqlite3"
require "fileutils"

# Daily consistent snapshot of the primary database (VACUUM INTO). Cache, queue and cable
# databases are disposable and not backed up.
class DatabaseBackupJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: "database_backup"

  class IntegrityError < StandardError; end

  def perform
    # The accounts of its visitors are deleted for good (Demo).
    return if Demo.enabled?

    dir = FileBackups.ensure_root!.join("db")
    FileUtils.mkdir_p(dir, mode: 0o700)
    target = free_target(dir)

    begin
      snapshot(target)
      verify!(target)
      File.chmod(0o600, target)
    rescue Exception => e # rubocop:disable Lint/RescueException
      FileUtils.rm_f(target)
      Rails.logger.error("DatabaseBackupJob failed: #{e.class}: #{e.message}")
      raise
    end

    prune(dir)
    Rails.logger.info("DatabaseBackupJob wrote #{target}")
    target
  end

  private

  def source_path
    Rails.root.join(ApplicationRecord.connection_db_config.database)
  end

  def free_target(dir)
    stamp = Time.now.utc.strftime("%Y%m%dT%H%M%SZ")
    base = "snugread-#{Rails.env}-#{stamp}"
    target = dir.join("#{base}.sqlite3")
    n = 0
    target = dir.join("#{base}-#{n += 1}.sqlite3") while target.exist?
    target
  end

  def snapshot(target)
    quoted = ApplicationRecord.connection.quote(target.to_s)
    db = SQLite3::Database.new(source_path.to_s)
    db.execute("VACUUM INTO #{quoted}")
  ensure
    db&.close
  end

  def verify!(target)
    db = SQLite3::Database.new(target.to_s, readonly: true)
    result = db.execute("PRAGMA integrity_check").flatten
    raise IntegrityError, "integrity_check failed: #{result.join('; ')}" unless result == [ "ok" ]
  ensure
    db&.close
  end

  def prune(dir)
    keep = [ ENV.fetch("SNUGREAD_DB_BACKUP_KEEP", 14).to_i, 1 ].max
    files = dir.glob("snugread-*.sqlite3").sort_by do |f|
      name = f.basename.to_s
      [ name[/\d{8}T\d{6}Z/].to_s, name[/-(\d+)\.sqlite3\z/, 1].to_i ]
    end
    files[0...-keep].each { |f| FileUtils.rm_f(f) }
  end
end
