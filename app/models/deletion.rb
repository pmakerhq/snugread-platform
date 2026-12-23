# The trace of a record a user deleted, so that clients syncing incrementally learn about it (see Syncable).
# ponytail: never pruned, one small row per deleted record; prune with a "sync again from scratch" answer if it grows.
# == Schema Information
#
# Table name: deletions
#
#  id          :integer          not null, primary key
#  deleted_at  :datetime         not null
#  record_type :string           not null
#  record_id   :bigint           not null
#  user_id     :integer          not null
#
# Indexes
#
#  index_deletions_on_user_id_and_record_type_and_deleted_at  (user_id,record_type,deleted_at)
#  index_deletions_on_user_id_and_record_type_and_record_id   (user_id,record_type,record_id) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
class Deletion < ApplicationRecord
  belongs_to :user
end
