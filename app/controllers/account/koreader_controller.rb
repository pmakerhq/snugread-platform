module Account
  # KOReader sync, explained and set up: the address, and the password made for it (KoreaderCredential).
  class KoreaderController < ApplicationController
    before_action :load_state

    def show
    end

    # Renders the password in the response: it is never redirected, flashed or stored.
    def create
      @password = KoreaderCredential.generate(Current.user)
      @credential = Current.user.reload_koreader_credential
      response.headers["Cache-Control"] = "no-store"
      render :show, status: :created
    end

    def destroy
      @credential&.destroy!
      redirect_to account_koreader_path, notice: t(".turned_off"), status: :see_other
    end

    private
      def load_state
        @credential = Current.user.koreader_credential
        @address = Koreader::Address.new(request)
      end
  end
end
