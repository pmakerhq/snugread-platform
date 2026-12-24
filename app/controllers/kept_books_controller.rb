# Offline reading. HTML is the "On this device" page, filled by the browser: only it knows what it keeps. JSON tells the
# browser who is signed in and what the server has for these books now.
class KeptBooksController < ApplicationController
  MAX_IDS = 500

  # shell: the same page without the navigation, kept by the browser and opened when there is no network.
  def index
    respond_to do |format|
      format.html { render layout: params[:shell] ? "offline" : "application" }
      format.json do
        response.headers["Cache-Control"] = "no-store"
        @copies = KeptBooks.new(Current.user, params[:ids].to_s.split(",").first(MAX_IDS)).copies
      end
    end
  end
end
