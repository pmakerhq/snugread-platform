module Api
  module V1
    module Stats
      # The token user's own years in reading. Never takes a user id: nobody sees another user's.
      class YearsController < BaseController
        include ReaderTimeZone

        def index
          @years = YearInReading.years(user: Current.user)
        end

        def show
          @year = YearInReading.find(user: Current.user, year: params[:year])
        end
      end
    end
  end
end
