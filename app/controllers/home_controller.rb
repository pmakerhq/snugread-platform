class HomeController < ApplicationController
  include ReaderTimeZone

  # One library: straight to its books. Otherwise the list of libraries.
  def show
    libraries = Library.order(:name).to_a
    return redirect_to library_path(libraries.first.slug) if libraries.one?

    @libraries = libraries
    @stats = Library.stats
    @shelves = Library.shelves
    @tonight = Tonight.new(Current.user)
    @highlight_returns = HighlightReturn.today(Current.user)
    @shared_goals = SharedGoal.pending_for(Current.user).for_display
    render "libraries/index"
  end
end
