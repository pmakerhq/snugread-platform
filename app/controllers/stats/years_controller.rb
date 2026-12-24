# The signed-in user's own years in reading. Never takes a user id: nobody sees another user's.
class Stats::YearsController < ApplicationController
  include ReaderTimeZone

  def index
    redirect_to stats_year_path(YearInReading.years(user: Current.user).first || Time.zone.today.year)
  end

  def show
    @year = YearInReading.find(user: Current.user, year: params[:year])
    @years = [ @year.year, *YearInReading.years(user: Current.user) ].uniq.sort.reverse
  end
end
