module Api
  module V1
    class TonightController < BaseController
      MINUTES = (5..240)

      before_action { @tonight = Tonight.new(Current.user) }

      def show
      end

      def fits
        minutes = Integer(params.expect(:minutes).to_s, 10, exception: false)
        return render_invalid(%w[ minutes ]) unless minutes && MINUTES.cover?(minutes)

        @fits = @tonight.fits(minutes)
      end
    end
  end
end
