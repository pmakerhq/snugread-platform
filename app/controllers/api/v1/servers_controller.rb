module Api
  module V1
    # What a client must know about this server, sign-in screen included: open to clients without a token, so nothing private.
    class ServersController < BaseController
      skip_before_action :authenticate

      def show
      end
    end
  end
end
