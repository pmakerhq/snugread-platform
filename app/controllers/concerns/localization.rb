# Locale resolution: signed-in user's preference, then the language picked in the setup wizard,
# then Accept-Language, then the default.
# Only locales from I18n.available_locales are ever set.
module Localization
  extend ActiveSupport::Concern

  included do
    around_action :switch_locale
  end

  private
    def switch_locale(&action)
      I18n.with_locale(preferred_locale, &action)
    end

    def preferred_locale
      user_locale || session_locale || browser_locale || I18n.default_locale
    end

    def user_locale
      locale = resume_session&.user&.locale
      locale.to_sym if locale.present? && I18n.available_locales.map(&:to_s).include?(locale)
    end

    def session_locale
      locale = session[:locale].to_s
      locale.to_sym if I18n.available_locales.map(&:to_s).include?(locale)
    end

    # Highest-quality language whose primary subtag we support ("fr-CA" matches fr).
    def browser_locale
      available = I18n.available_locales.map(&:to_s)
      request.headers["Accept-Language"].to_s.split(",").filter_map { |part|
        tag, *params = part.strip.split(";")
        quality = params.empty? ? 1.0 : params.first.strip[/\Aq=(\d(?:\.\d+)?)\z/, 1]&.to_f
        language = tag.to_s.strip.split("-").first.to_s.downcase
        [ language, quality ] if quality&.positive? && available.include?(language)
      }.max_by(&:last)&.first&.to_sym
    end
end
