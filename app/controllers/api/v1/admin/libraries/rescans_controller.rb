module Api
  module V1
    module Admin
      module Libraries
        class RescansController < Admin::BaseController
          self.default_rate_limit = false
          api_rate_limit to: 10

          def create
            LibraryScanJob.perform_later(Library.find(params[:library_id]))
            head :accepted
          end
        end
      end
    end
  end
end
