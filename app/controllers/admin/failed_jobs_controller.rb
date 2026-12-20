module Admin
  # Retry or discard a background job that failed for good, from the Activity page.
  class FailedJobsController < BaseController
    before_action :set_execution

    def retry
      @execution.retry
      Attention.changed
      redirect_to admin_activity_path, notice: t(".queued")
    end

    def destroy
      @execution.discard
      Attention.changed
      redirect_to admin_activity_path, notice: t(".discarded")
    end

    private
      def set_execution
        @execution = SolidQueue::FailedExecution.find_by!(job_id: params[:id])
      end
  end
end
