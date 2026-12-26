# One bulk action on a page of books, run in the background by BulkOperationJob. The row is the
# persisted summary the user reads afterwards; it expires after RETENTION.
# == Schema Information
#
# Table name: bulk_operations
#
#  id              :integer          not null, primary key
#  action          :string           not null
#  book_ids        :json             not null
#  failed_count    :integer          default(0), not null
#  failures        :json             not null
#  finished_at     :datetime
#  params          :json             not null
#  status          :string           default("pending"), not null
#  succeeded_count :integer          default(0), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  user_id         :integer          not null
#
# Indexes
#
#  index_bulk_operations_on_created_at              (created_at)
#  index_bulk_operations_on_user_id_and_created_at  (user_id,created_at)
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
class BulkOperation < ApplicationRecord
  ACTIONS = %w[ set_series set_authors add_author set_language add_tags remove_tags identify add_to_collection move_to_library remove_from_library ].freeze
  # Every action but filing books into one's own collections changes the shared library.
  ADMIN_ACTIONS = (ACTIONS - %w[ add_to_collection ]).freeze
  # Request fields each action reads; anything else is dropped.
  PARAMS = { "set_series" => %w[ series_name number ], "set_authors" => %w[ authors ], "add_author" => %w[ authors ],
             "set_language" => %w[ language ], "add_tags" => %w[ tags ], "remove_tags" => %w[ tags ],
             "identify" => [], "add_to_collection" => %w[ collection_id ],
             "move_to_library" => %w[ library_id ], "remove_from_library" => [] }.freeze
  MAX_BOOKS = 100
  RETENTION = 30.days

  belongs_to :user

  enum :status, { pending: "pending", running: "running", completed: "completed", failed: "failed" }, validate: true

  validates :action, inclusion: { in: ACTIONS }
  validates :book_ids, length: { in: 1..MAX_BOOKS }
  validate :admin_only_actions_by_admins, on: :create

  scope :expired, -> { where(created_at: ...RETENTION.ago) }

  # A new operation from the fields of a request, without the books that do not exist.
  def self.build_for(user, action, attributes)
    # Someone else's collection looks missing, as everywhere else.
    user.collections.find(attributes["collection_id"]) if action == "add_to_collection"
    Library.find(attributes["library_id"]) if action == "move_to_library"

    ids = Array(attributes["book_ids"]).map(&:to_i).uniq
    user.bulk_operations.new(action:, params: attributes.slice(*PARAMS.fetch(action, [])),
                             book_ids: ids.size > MAX_BOOKS ? ids : ids & Book.where(id: ids).ids)
  end

  def admin_action? = action.in?(ADMIN_ACTIONS)

  # Whether the user may run this action right now (re-checked by the job: roles change).
  def permitted? = user.active? && (!admin_action? || user.admin?)

  def finished? = completed? || failed?

  # In the order they were selected, which is the order on screen.
  def books = Book.where(id: book_ids).sort_by { book_ids.index(it.id) }

  private
    def admin_only_actions_by_admins
      errors.add(:action, :forbidden) if user && admin_action? && !user.admin?
    end
end
