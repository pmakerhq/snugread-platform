module Api
  module V1
    # Both answer with the new suggestion.
    class TonightRefusalsController < BaseController
      def create
        zone = ActiveSupport::TimeZone[params[:time_zone].to_s] if params[:time_zone].present?
        return render_invalid(%w[ time_zone ]) if params[:time_zone].present? && zone.nil?

        TonightRefusal.refuse!(user: Current.user, book: Book.browsable.find(params.expect(:book_id)), zone:)
        render_tonight
      end

      def destroy
        Current.user.tonight_refusals.delete_all
        render_tonight
      end

      private
        def render_tonight
          @tonight = Tonight.new(Current.user)
          render "api/v1/tonight/show"
        end
    end
  end
end
