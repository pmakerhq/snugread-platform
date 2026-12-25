module Api
  module V1
    # What a client must know about this server, sign-in screen included: open to clients without a token, so nothing private.
    class ServersController < BaseController
      # What was added to version 1 of the API, so that a client knows without trying. A name never leaves the list.
      FEATURES = %w[ book_text_search book_changes api_token_creation duplicated_pages book_verification search_by_meaning_state ].freeze

      skip_before_action :authenticate

      def show
      end
    end
  end
end
