module Koreader
  class UsersController < BaseController
    skip_before_action :authenticate, only: :create

    # "Login" in KOReader.
    def show
      render json: { authorized: "OK" }
    end

    # "Register" in KOReader: accounts and passwords are created in SnugRead.
    def create
      refuse :registration_disabled
    end
  end
end
