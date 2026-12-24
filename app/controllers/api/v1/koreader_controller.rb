module Api
  module V1
    # KOReader sync of the current user: what to type in KOReader, and the password made for it.
    class KoreaderController < BaseController
      before_action { @address = Koreader::Address.new(request) }

      def show
      end

      # The password is in this response only.
      def create
        @password = KoreaderCredential.generate(Current.user)
        Current.user.reload_koreader_credential
        response.headers["Cache-Control"] = "no-store"
        render :show, status: :created
      end

      def destroy
        Current.user.koreader_credential&.destroy!
        head :no_content
      end
    end
  end
end
