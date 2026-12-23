module Api
  module V1
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods

      DEFAULT_PER_PAGE = 100
      MAX_PER_PAGE = 500

      # Controllers with their own limits (see api_rate_limit) turn the 300/min default off.
      class_attribute :default_rate_limit, default: true

      # Per token when the token is valid, per IP otherwise, so unauthenticated attempts are limited too.
      def self.api_rate_limit(to:, **options)
        rate_limit to: to, within: 1.minute, by: -> { api_token&.id || request.remote_ip },
          with: -> { render_error :too_many_requests, "rate_limited", "Too many requests" }, **options
      end

      # Declared first so unauthenticated attempts are limited before anything else runs.
      api_rate_limit to: 300, if: -> { default_rate_limit }

      before_action :parse_body
      before_action :authenticate

      class InvalidCursor < StandardError; end

      rescue_from InvalidCursor do
        render_error :unprocessable_content, "invalid_cursor", "Invalid cursor"
      end

      rescue_from ActiveRecord::RecordNotFound do |error|
        render_error :not_found, "not_found", "#{error.model&.titleize || "Record"} not found"
      end
      rescue_from ActionController::ParameterMissing do |error|
        render_error :bad_request, "bad_request", error.message
      end
      rescue_from ActionDispatch::Http::Parameters::ParseError do
        render_error :bad_request, "bad_request", "Malformed JSON body"
      end
      rescue_from ActiveRecord::RecordInvalid do |error|
        render_error :unprocessable_content, "unprocessable", error.message, details: error.record.errors.to_hash
      end

      private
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

        def unauthorized
          response.headers["WWW-Authenticate"] = 'Bearer realm="SnugRead"'
          render_error :unauthorized, "unauthorized", "Invalid or missing API token"
        end

        # Same rule as the web, where members get a 403 for the actions of admins.
        def require_admin
          forbidden "Admins only" unless Current.user.admin?
        end

        def forbidden(message = "Forbidden")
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

        # Keyset pagination: scope must have a stable order ending with id. Sets @pagy for api/v1/shared/_pagination.
        def paginate(scope)
          cursor = params[:cursor].presence
          raise InvalidCursor if cursor && !Pagy::Keyset.decode(cursor).is_a?(Array)

          # Cursor times keep their microseconds: the default JSON precision is 3 digits, which makes the last row of a page come back on the next one.
          @pagy = Pagy::Keyset.new(scope, limit: per_page, page: cursor,
                                          pre_serialize: ->(attributes) { attributes.transform_values! { _1.respond_to?(:utc) ? _1.utc.iso8601(6) : _1 } })
          @pagy.records
        end

        def per_page
          (params[:per_page].presence || DEFAULT_PER_PAGE).to_i.clamp(1, MAX_PER_PAGE)
        end
    end
  end
end
