module Extractors
  # The file cannot be analyzed. Carries an i18n key (under extractors.errors) and interpolations
  # so the message can be translated when displayed.
  class UnreadableFile < StandardError
    attr_reader :key, :interpolations

    def initialize(key, **interpolations)
      @key = key
      @interpolations = interpolations
      super(translate)
    end

    def translate(locale: I18n.locale) = I18n.t("extractors.errors.#{key}", locale:, **interpolations)
  end
end
