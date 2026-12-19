require "digest"
require "fileutils"
require "securerandom"

# Safety net for book files: originals are copied (or moved, on removal) into the backup
# root before SnugRead changes their content. Moves and renames never need a backup.
module FileBackups
  class Error < StandardError; end

  module_function

  def root
    Pathname(ENV.fetch("SNUGREAD_BACKUP_PATH") { Rails.root.join("storage/backups") }).expand_path
  end

  # Backs up the original, yields a temp path (same directory) for the new content, then
  # atomically swaps it in. On any failure the original is untouched and the backup is kept.
  def protect!(absolute_path, reason:, details: {})
    path = existing_file!(absolute_path)
    check_reason!(reason)
    checksum = sha256(path)
    backup = copy_to_backup(path, reason)
    record = create_record!(path, backup, checksum, reason, details)

    tmp = path.dirname.join(".#{path.basename}.snugread-tmp")
    begin
      yield tmp.to_s
      raise Error, "#{path} changed during modification" unless sha256(path) == checksum

      File.open(tmp, "r+") { |file| file.fsync }
      File.rename(tmp, path)
    rescue Exception # rubocop:disable Lint/RescueException
      FileUtils.rm_f(tmp)
      raise
    end
    record
  end

  # Moves (not copies) the file into the backup area, e.g. when a book is removed.
  def stash!(absolute_path, reason: "removed", details: {})
    path = existing_file!(absolute_path)
    check_reason!(reason)
    checksum = sha256(path)
    target = backup_target(path, reason)
    begin
      File.rename(path, target)
    rescue Errno::EXDEV
      FileUtils.cp(path, target, preserve: true)
      raise Error, "stash verification failed for #{path}" unless sha256(target) == checksum

      File.delete(path)
    end
    File.chmod(0o600, target)
    create_record!(path, target, checksum, reason, details)
  end

  # Copies the backup back; never overwrites. Returns the restored path.
  def restore!(file_backup)
    source = Pathname(file_backup.backup_path)
    raise Error, "backup file missing: #{source}" unless source.file?

    destination = free_destination(Pathname(file_backup.original_path))
    FileUtils.mkdir_p(destination.dirname)
    FileUtils.cp(source, destination, preserve: true)
    file_backup.update!(restored_at: Time.current)
    destination
  end

  def ensure_root!
    FileUtils.mkdir_p(root, mode: 0o700)
    raise Error, "backup root is not writable: #{root}" unless root.writable?

    root
  end

  def sha256(path) = Digest::SHA256.file(path).hexdigest

  def existing_file!(absolute_path)
    path = Pathname(absolute_path)
    raise ArgumentError, "absolute path required: #{path}" unless path.absolute?
    raise Error, "file not found: #{path}" unless path.file?

    path
  end

  def check_reason!(reason)
    raise ArgumentError, "unknown reason: #{reason}" unless FileBackup::REASONS.include?(reason)
  end

  def backup_target(path, reason)
    now = Time.now.utc
    dir = ensure_root!.join("files", now.strftime("%Y"), now.strftime("%m"),
                            "#{now.strftime('%Y%m%dT%H%M%SZ')}-#{reason}-#{SecureRandom.hex(4)}")
    FileUtils.mkdir_p(dir, mode: 0o700)
    dir.join(path.basename)
  end

  def copy_to_backup(path, reason)
    target = backup_target(path, reason)
    begin
      FileUtils.cp(path, target, preserve: true)
      File.chmod(0o600, target)
      raise Error, "backup verification failed for #{path}" unless sha256(target) == sha256(path)
    rescue Exception # rubocop:disable Lint/RescueException
      FileUtils.rm_rf(target.dirname)
      raise
    end
    target
  end

  def create_record!(path, backup, checksum, reason, details)
    FileBackup.create!(original_path: path.to_s, backup_path: backup.to_s, checksum: checksum,
                       file_size: backup.size, reason: reason, details: details)
  end

  def free_destination(original)
    return original unless original.exist?

    base = original.basename(original.extname).to_s
    ext = original.extname
    candidate = original.dirname.join("#{base} (restored)#{ext}")
    n = 1
    candidate = original.dirname.join("#{base} (restored #{n += 1})#{ext}") while candidate.exist?
    candidate
  end
end
