module Books
  # Puts a book's file back as it was before SnugRead wrote into it (one of its FileBackups). The
  # current file is backed up first, so a restore can itself be undone. The fields those writes changed
  # are unlocked, so the analysis that follows takes the restored file's own values again.
  module FileRestore
    class Refused < StandardError; end

    module_function

    def call(book, backup)
      raise Refused, I18n.t("books.file_restores.read_only") unless book.library.writable?
      raise Refused, I18n.t("books.file_restores.missing") unless File.file?(backup.backup_path) && File.file?(book.absolute_path)

      path = book.absolute_path
      FileBackups.protect!(path, reason: "restore", details: { file_backup_id: backup.id }) { |temp| FileUtils.cp(backup.backup_path, temp) }
        .update!(book:)
      backup.update!(restored_at: Time.current)

      fields = BookChange.where(file_backup: backup).distinct.pluck(:field)
      book.unlock_metadata(fields.include?("title") ? fields + %w[ sort_title ] : fields)
      stat = File.stat(path)
      book.update!(checksum: FileBackups.sha256(path), file_size: stat.size, file_mtime: stat.mtime.floor(6), verified_at: nil)
      BookAnalysisJob.perform_later(book)
    end
  end
end
