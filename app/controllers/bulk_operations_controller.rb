# Bulk actions on a page of books. Everything is re-checked in BulkOperationJob; here the request is
# validated and queued.
class BulkOperationsController < ApplicationController
  rate_limit to: 20, within: 1.minute, by: -> { Current.user.id }, only: :create

  def create
    attributes = params.expect(bulk_operation: [ :action, :series_name, :number, :authors, :language, :tags, :collection_id, :library_id, { book_ids: [] } ]).to_h
    action = attributes["action"].to_s
    return head :forbidden if action.in?(BulkOperation::ADMIN_ACTIONS) && !Current.user.admin?

    @bulk_operation = BulkOperation.build_for(Current.user, action, attributes)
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
