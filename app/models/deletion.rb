# The trace of a deleted record, so that clients syncing incrementally learn about it. Syncable is the only one to write
# it. It has the user the record belonged to or, for a book deleted for good, the library.
# ponytail: never pruned, one small row per deleted record; prune with a "sync again from scratch" answer if it grows.
# == Schema Information
#
# Table name: deletions
#
#  id          :integer          not null, primary key
#  deleted_at  :datetime         not null
#  record_type :string           not null
#  library_id  :bigint
#  record_id   :bigint           not null
#  user_id     :integer
#
# Indexes
#
#  index_deletions_on_record_type_and_deleted_at             (record_type,deleted_at)
#  index_deletions_on_user_id_and_record_type_and_record_id  (user_id,record_type,record_id) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
class Deletion < ApplicationRecord
  belongs_to :user, optional: true
end
