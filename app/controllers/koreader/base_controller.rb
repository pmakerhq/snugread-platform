module Koreader
  # The KOReader sync protocol (docs/decisions/0005-koreader-sync.md): what the stock kosync plugin sends and
  # expects, errors included. The user signs in with a KoreaderCredential in two headers, on every request.
  class BaseController < ActionController::API
    include Localization

    # The codes of the reference server. The plugin shows the message of a refused sign-in or registration.
    ERRORS = { unauthorized: [ 401, 2001 ], registration_disabled: [ 402, 2005 ], invalid_request: [ 403, 2003 ],
               missing_document: [ 403, 2004 ], unservable_document: [ 403, 2007 ], rate_limited: [ 429, 2000 ] }.freeze

    # Sign-in attempts that fail, then everything: a device that was offline sends its queue at once.
    rate_limit to: 20, within: 1.minute, by: -> { request.remote_ip }, with: -> { refuse :rate_limited }, name: "refused", unless: -> { credential }
    rate_limit to: 300, within: 1.minute, by: -> { credential.user_id }, with: -> { refuse :rate_limited }, name: "sync", if: -> { credential }

    before_action :authenticate

    rescue_from ActionDispatch::Http::Parameters::ParseError, ActiveRecord::RecordInvalid do
      refuse :invalid_request
    end

    private
      # KOReader does not tell its language: a refused sign-in answers in the default one.
      def user_locale = credential&.user&.locale&.to_sym
      def session_locale = nil

      def authenticate
        return refuse(:unauthorized) unless credential

        credential.touch_last_used
      end

      def credential
        return @credential if defined?(@credential)

        @credential = KoreaderCredential.authenticate(request.headers["x-auth-user"], request.headers["x-auth-key"])
      end

      def refuse(reason)
        status, code = ERRORS.fetch(reason)
        render status:, json: { code:, message: I18n.t(reason, scope: "koreader.errors") }
      end
  end
end
