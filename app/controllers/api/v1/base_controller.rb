module Api
  module V1
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods
      include Localization
      # After an update of the server that adds fields, a client with an ETag gets them.
      include ActionController::EtagWithTemplateDigest

      # Set around the whole action instead (process_action): rescue_from answers after the callbacks.
      skip_around_action :switch_locale

      DEFAULT_PER_PAGE = 100
      MAX_PER_PAGE = 500

      # Controllers with their own limits (see api_rate_limit) turn the 300/min default off.
      class_attribute :default_rate_limit, default: true

      # Per token when the token is valid, per IP otherwise, so unauthenticated attempts are limited too.
      def self.api_rate_limit(to:, **options)
        rate_limit to: to, within: 1.minute, by: -> { api_token&.id || request.remote_ip },
          with: -> { render_error :too_many_requests, "rate_limited", I18n.t("api.errors.rate_limited") }, **options
      end

      # Declared first so unauthenticated attempts are limited before anything else runs.
      api_rate_limit to: 300, if: -> { default_rate_limit }

      before_action :parse_body
      before_action :authenticate

      class InvalidCursor < StandardError; end

      rescue_from InvalidCursor do
        render_error :unprocessable_content, "invalid_cursor", I18n.t("api.errors.invalid_cursor")
      end

      rescue_from ActiveRecord::RecordNotFound do |error|
        render_error :not_found, "not_found", I18n.t("api.errors.not_found", model: error.model&.safe_constantize&.model_name&.human || I18n.t("api.errors.record"))
      end
      rescue_from ActionController::ParameterMissing do |error|
        render_error :bad_request, "bad_request", I18n.t("api.errors.missing_parameter", name: error.param)
      end
      rescue_from ActionDispatch::Http::Parameters::ParseError do
        render_error :bad_request, "bad_request", I18n.t("api.errors.malformed_json")
      end
      rescue_from ClientTimes::Invalid do
        render_error :unprocessable_content, "unprocessable", I18n.t("api.errors.invalid_offline_time")
      end
      rescue_from ActiveRecord::RecordInvalid do |error|
        render_error :unprocessable_content, "unprocessable", error.message, details: error.record.errors.to_hash
      end

      private
        def process_action(*)
          switch_locale { super }
        end

        # The rules of the web (Localization), with the user of the token and no session.
        def user_locale = api_token&.user&.locale&.to_sym
        def session_locale = nil

        # Raises on a malformed JSON body (rescued as 400) before anything else reads the params.
        def parse_body
          request.request_parameters
        end

        def authenticate
          if api_token
            Current.api_token = api_token
            api_token.touch_last_used
          else
            unauthorized
          end
        end

        def api_token
          return @api_token if defined?(@api_token)

          @api_token = authenticate_with_http_token { |plaintext, _options| ApiToken.authenticate(plaintext) }
        end

        def unauthorized(code = "unauthorized", message = I18n.t("api.errors.unauthorized"))
          response.headers["WWW-Authenticate"] = 'Bearer realm="SnugRead"'
          render_error :unauthorized, code, message
        end

        # Same rule as the web, where members get a 403 for the actions of admins.
        def require_admin
          forbidden I18n.t("api.errors.admins_only") unless Current.user.admin?
        end

        def forbidden(message = I18n.t("api.errors.forbidden"))
          render_error :forbidden, "forbidden", message
        end

        def read_only_library(message = I18n.t("books.file_restores.read_only"))
          render_error :forbidden, "read_only_library", message
        end

        def unprocessable(message, details: nil)
          render_error :unprocessable_content, "unprocessable", message, details: details
        end

        def render_error(status, code, message, details: nil)
          render status: status, json: { error: { code: code, message: message, details: details }.compact }
        end

        # Refused request values, by name, in the format of validation errors.
        def render_invalid(keys)
          unprocessable I18n.t("api.errors.invalid_values", names: keys.to_sentence), details: keys.index_with { [ I18n.t("api.errors.invalid_value") ] }
        end

        # A Readium Locator is free-form JSON: the models check its shape.
        def locator_param
          locator = params[:locator]
          locator.is_a?(ActionController::Parameters) ? locator.to_unsafe_h : locator
        end

        # Keyset pagination: scope must have a stable order ending with id. Sets @pagy for api/v1/shared/_pagination.
        def paginate(scope)
          cursor = params[:cursor].presence
          raise InvalidCursor unless cursor.nil? || cursor.is_a?(String)

          # Cursor times keep their microseconds: the default JSON precision is 3 digits, which makes the last row of a page come back on the next one.
          @pagy = Pagy::Keyset.new(scope, limit: per_page, page: cursor,
                                          pre_serialize: ->(attributes) { attributes.transform_values! { _1.respond_to?(:utc) ? _1.utc.iso8601(6) : _1 } })
          # Pagy starts again from the first page when it cannot read the cursor, or when it comes from another list.
          raise InvalidCursor if cursor && @pagy.page.nil?

          @pagy.records
        end

        # Offset pagination behind the same cursor contract, for the sorts a keyset cannot express (SQL expressions).
        # The scope may be an Array. The cursor is a page number; a page past the end, when rows were removed meanwhile, is empty.
        def paginate_by_offset(scope)
          cursor = params[:cursor].presence || "1"
          raise InvalidCursor unless cursor.is_a?(String) && cursor.match?(/\A[1-9]\d{0,8}\z/)

          options = { limit: per_page, page: cursor.to_i, raise_range_error: false }
          if scope.is_a?(Array)
            @pagy = Pagy::Offset.new(count: scope.size, **options)
            return scope[@pagy.offset, @pagy.limit] || []
          end

          @pagy = Pagy::Offset::Countless.new(**options)
          @pagy.records(scope)
        end

        # A controller can have its own DEFAULT_PER_PAGE and MAX_PER_PAGE. A list or an object counts as not given.
        def per_page
          given = params[:per_page].presence
          given = self.class::DEFAULT_PER_PAGE unless given.is_a?(String) || given.is_a?(Integer)
          given.to_i.clamp(1, self.class::MAX_PER_PAGE)
        end
    end
  end
end
