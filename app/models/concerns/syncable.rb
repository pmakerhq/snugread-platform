# Records that clients sync incrementally: those of one user, and the books of a library. Every destroy leaves a
# Deletion, whoever asks for it (the web, the API, a deleted book), so these records must be destroyed, never removed
# with delete_all. Destroy them in short transactions: a deletion is dated when it is written, but clients only see it
# once committed.
module Syncable
  extend ActiveSupport::Concern

  included do
    # The column clients know a record by.
    class_attribute :sync_key, default: :id
    # What the record belongs to, a column of both tables: its user, or for a book its library.
    class_attribute :sync_owner, default: :user_id
    # True on the tombstones listed by .changed_since: only the owner, the sync key and the dates are set.
    attribute :deleted, :boolean, default: false

    after_destroy :record_deletion
  end

  class_methods do
    # The user's records in a stable order. With `since`, only what changed after it, deletions included.
    def sync_for(user, since: nil)
      (since ? changed_since(since) : all).where(user: user).order(arel_table[:updated_at].asc, arel_table[sync_key].asc)
    end

    # Records changed after a time, and the tombstones of those deleted since.
    def changed_since(time)
      changed = unscoped.where(arel_table[:updated_at].gt(time)).select(*column_names, "FALSE AS deleted")
      from(Arel::Nodes::As.new(changed.arel.union(:all, tombstones(time).arel), arel_table))
    end

    private
      # Deletions with the columns of this table. The casts give both sides the same types: without them SQLite sorts
      # every changed record again for each page instead of reading the indexes in order.
      def tombstones(time)
        values = { sync_owner.to_s => sync_owner, sync_key.to_s => "record_id", "updated_at" => "deleted_at", "removed_at" => "deleted_at" }
        Deletion.where(record_type: name).where(Deletion.arel_table[:deleted_at].gt(time))
          .select(*columns.map { |column| "#{values.fetch(column.name, "CAST(NULL AS #{column.sql_type})")} AS #{column.name}" }, "TRUE AS deleted")
      end
  end

  private
    def record_deletion
      Deletion.upsert({ sync_owner => self[sync_owner], record_type: self.class.name, record_id: self[sync_key], deleted_at: Time.current },
        unique_by: %i[ user_id record_type record_id ])
    end
end
