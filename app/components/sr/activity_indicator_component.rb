module Sr
  # Header indicator of the background work: "Analyzing 37 of 100 books", with a popover listing what
  # runs and what failed. Renders only a polite status region when idle, so a screen reader hears one
  # message when work starts and not one per book.
  class ActivityIndicatorComponent < ApplicationComponent
    def initialize(activity:, admin: false)
      @activity = activity
      @admin = admin
    end

    private
      attr_reader :activity

      def admin? = @admin

      def title_of(book) = book.title.presence || File.basename(book.relative_path, ".*")
  end
end
