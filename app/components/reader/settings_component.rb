module Reader
  # Display settings opened from the reader toolbar: a bottom sheet with theme, font, size and margins.
  # PDFs (and comics) only get the theme; font, size and margins are for reflowable books.
  class SettingsComponent < ApplicationComponent
    FONT_SIZE_STEPS = [ 80, 90, 100, 120, 140, 170, 200 ].freeze

    def initialize(settings:, reflowable: true)
      @settings = settings
      @reflowable = reflowable
    end

    attr_reader :settings

    def reflowable? = @reflowable

    def options(key, values)
      values.map { |value| [ value, t("reader.settings_component.#{key}.#{value}") ] }
    end

    def checked?(key, value) = settings[key].to_s == value.to_s
  end
end
