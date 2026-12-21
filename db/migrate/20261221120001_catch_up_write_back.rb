# Books identified before "Write corrected metadata into files" was turned on were never written. When it
# already is on, they are written once (runs once on boot via db:prepare; each write is idempotent).
class CatchUpWriteBack < ActiveRecord::Migration[8.1]
  def up
    MetadataWriteBackCatchUpJob.perform_later if Setting.first&.write_corrections?
  end

  def down
  end
end
