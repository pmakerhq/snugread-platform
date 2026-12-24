module Api
  module V1
    module Admin
      class SettingsController < BaseController
        before_action { @setting = Setting.instance }

        def show
          Dictionaries.prepare
        end

        def update
          @setting.update!(params.permit(:ai_identification, :write_corrections, :reading_assistant, :reading_assistant_cloud, :wiktionary_lookup, :transcription).compact)
          render :show
        end
      end
    end
  end
end
