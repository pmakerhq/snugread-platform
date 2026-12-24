module Admin
  # Instance-wide switches (Setting). AI identification is offered only when a backend is configured, the reading
  # assistant only when a feature uses it too.
  class SettingsController < BaseController
    def show
      @setting = Setting.instance
      Dictionaries.prepare
    end

    def update
      @setting = Setting.instance
      if @setting.update(params.expect(setting: %i[ ai_identification write_corrections reading_assistant reading_assistant_cloud wiktionary_lookup transcription ]))
        redirect_to admin_settings_path, notice: t(".updated")
      else
        render :show, status: :unprocessable_entity
      end
    end
  end
end
