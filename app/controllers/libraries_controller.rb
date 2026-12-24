class LibrariesController < ApplicationController
  include ReadStatusFilter
  include ReaderTimeZone

  # i18n-tasks-use t("review_filter.needs_review")
  # i18n-tasks-use t("review_filter.verified")
  REVIEW_FILTERS = %w[ needs_review verified ].freeze

  def index
    @libraries = Library.order(:name)
    @stats = Library.stats
    @shelves = Library.shelves
  end

  def show
    @library = Library.find_by!(slug: params[:slug])
    @sort = Book::SORTS.key?(params[:sort]) ? params[:sort] : "title"
    @pagy, @books = pagy(:offset, filter_by_review(filter_by_read_status(@library.books.listable.with_card_data)).sorted_by(@sort), limit: 48)
    # The only library is the home page (HomeController).
    if !turbo_frame_request? && Library.one?
      @tonight = Tonight.new(Current.user)
      @highlight_returns = HighlightReturn.today(Current.user)
      @shared_goals = SharedGoal.pending_for(Current.user).for_display
    end
  end

  private
    # Admins only: books whose metadata needs a look, or books verified end to end (Books::Verification).
    def filter_by_review(books)
      @review = params[:review].to_s.presence_in(REVIEW_FILTERS) if Current.user.admin?
      @review ? books.public_send(@review) : books
    end
end
