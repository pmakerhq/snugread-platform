namespace :snugread do
  namespace :backup do
    desc "Snapshot the primary database into the backup root"
    task db: :environment do
      puts "Database backup written to #{DatabaseBackupJob.perform_now}"
    end

    desc "Restore a backed-up file by FileBackup id (never overwrites)"
    task :restore_file, [ :id ] => :environment do |_task, args|
      abort "Usage: bin/rails snugread:backup:restore_file[ID]" if args[:id].blank?

      puts "Restored to #{FileBackups.restore!(FileBackup.find(args[:id]))}"
    end

    desc "List recent file backups (default 20)"
    task :list_files, [ :limit ] => :environment do |_task, args|
      FileBackup.order(created_at: :desc, id: :desc).limit((args[:limit] || 20).to_i).each do |b|
        puts [ b.id, b.created_at.utc.iso8601, b.reason, b.original_path, b.restored_at&.utc&.iso8601 ].compact.join("\t")
      end
    end
  end
end
