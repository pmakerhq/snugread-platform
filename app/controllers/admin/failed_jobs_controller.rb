module Admin
  # Retry or discard a background job that failed for good, from the Activity page.
  class FailedJobsController < BaseController
    before_action :set_job

    def retry
      @job.retry
      redirect_to admin_activity_path, notice: t(".queued")
    end

    def destroy
      @job.discard
      redirect_to admin_activity_path, notice: t(".discarded")
    end

    private
      def set_job
        @job = BackgroundJob.find_failed(params[:id]) or raise ActiveRecord::RecordNotFound
      end
  end
end
