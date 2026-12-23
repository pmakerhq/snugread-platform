module Api
  module V1
    module Admin
      class FailedJobsController < BaseController
        before_action :set_job

        def retry
          @job.retry
          head :accepted
        end

        def destroy
          @job.discard
          head :no_content
        end

        private
          def set_job
            @job = BackgroundJob.find_failed(params[:id]) or render_error :not_found, "not_found", I18n.t("api.errors.unknown_failed_job")
          end
      end
    end
  end
end
