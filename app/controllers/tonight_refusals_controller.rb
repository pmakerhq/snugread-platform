# "Something else": the book stays away until tomorrow. Destroy brings back everything refused today.
class TonightRefusalsController < ApplicationController
  def create
    book = Book.browsable.find(params.expect(:book_id))
    TonightRefusal.refuse!(user: Current.user, book:, zone: ActiveSupport::TimeZone[params[:time_zone].to_s])
    redirect_to tonight_path, status: :see_other
  end

  def destroy
    Current.user.tonight_refusals.delete_all
    redirect_to tonight_path, status: :see_other
  end
end
