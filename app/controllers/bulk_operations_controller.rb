# Bulk actions on a page of books. Everything is re-checked in BulkOperationJob; here the request is
# validated and queued.
class BulkOperationsController < ApplicationController
  # Form fields each action reads; anything else is dropped.
  PARAMS = { "set_series" => %w[ series_name number ], "set_authors" => %w[ authors ], "add_author" => %w[ authors ],
             "set_language" => %w[ language ], "add_tags" => %w[ tags ], "remove_tags" => %w[ tags ],
             "identify" => [], "add_to_collection" => %w[ collection_id ], "remove_from_library" => [] }.freeze

  rate_limit to: 20, within: 1.minute, by: -> { Current.user.id }, only: :create

  def create
    attributes = params.expect(bulk_operation: [ :action, :series_name, :number, :authors, :language, :tags, :collection_id, { book_ids: [] } ]).to_h
    action = attributes["action"].to_s
    return head :forbidden if action.in?(BulkOperation::ADMIN_ACTIONS) && !Current.user.admin?

    ids = Array(attributes["book_ids"]).map(&:to_i).uniq
    @bulk_operation = Current.user.bulk_operations.new(action:, params: attributes.slice(*PARAMS.fetch(action, [])),
                                                       book_ids: ids.size > BulkOperation::MAX_BOOKS ? ids : ids & Book.where(id: ids).ids)
    # Someone else's collection looks missing, as everywhere else.
    Current.user.collections.find(attributes["collection_id"]) if action == "add_to_collection"

    if @bulk_operation.save
      BulkOperationJob.perform_later(@bulk_operation)
      respond_to do |format|
        format.turbo_stream
        format.html { redirect_to @bulk_operation }
      end
    else
      message = @bulk_operation.errors.messages.values.flatten.to_sentence
      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.append("toasts", Sr::ToastComponent.new(title: message, tone: :danger)), status: :unprocessable_content }
        format.html { redirect_back_or_to root_path, alert: message }
      end
    end
  end

  def show
    @bulk_operation = Current.user.bulk_operations.find(params[:id])
  end
end
