module Api
  module V1
    module Admin
      class SettingsController < BaseController
        before_action { @setting = Setting.instance }

        def show
        end

        def update
          @setting.update!(params.permit(:ai_identification, :write_corrections).compact)
          render :show
        end
      end
    end
  end
end
