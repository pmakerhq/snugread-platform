# Records of one user that clients sync incrementally. Every destroy leaves a Deletion, whoever asks for it (the web,
# the API, a deleted book), so these records must be destroyed, never removed with delete_all. Destroy them in short
# transactions: a deletion is dated when it is written, but clients only see it once committed.
module Syncable
  extend ActiveSupport::Concern

  included do
    # The column clients know a record by.
    class_attribute :sync_key, default: :id
    # True on the tombstones listed by .sync_for: only the user, the sync key and updated_at are set.
    attribute :deleted, :boolean, default: false

    after_destroy :record_deletion
  end

  class_methods do
    # The user's records in a stable order. With `since`, only what changed after it, deletions included.
    def sync_for(user, since: nil)
      records = where(user: user)
      if since
        changed = records.where(arel_table[:updated_at].gt(since)).select(*column_names, "FALSE AS deleted")
        records = from(Arel::Nodes::As.new(changed.arel.union(:all, tombstones(user, since).arel), arel_table))
      end
      records.order(arel_table[:updated_at].asc, arel_table[sync_key].asc)
    end

    private
      # Deletions with the columns of this table.
      def tombstones(user, since)
        values = { "user_id" => "user_id", sync_key.to_s => "record_id", "updated_at" => "deleted_at" }
        Deletion.where(user: user, record_type: name).where(Deletion.arel_table[:deleted_at].gt(since))
          .select(*column_names.map { |column| "#{values.fetch(column, "NULL")} AS #{column}" }, "TRUE AS deleted")
      end
  end

  private
    def record_deletion
      Deletion.upsert({ user_id: user_id, record_type: self.class.name, record_id: self[sync_key], deleted_at: Time.current },
        unique_by: %i[ user_id record_type record_id ])
    end
end
