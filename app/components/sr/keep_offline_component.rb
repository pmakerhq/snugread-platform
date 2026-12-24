module Sr
  # "Keep on this device" for one book, with its download and its removal. The state is only known by the browser: the
  # keep-book controller shows the matching part, and nothing without it (no JavaScript, plain HTTP).
  # variant: :button on the book page, :menu inside a menu.
  class KeepOfflineComponent < ApplicationComponent
    def self.keepable?(book) = !book.failed? && (book.reflowable? || book.format_pdf? || book.comic?)

    def initialize(book:, variant: :button)
      @book = book
      @variant = variant
    end

    def render? = self.class.keepable?(@book)

    private
      def menu? = @variant == :menu

      def value = { id: @book.id, title: KeptBooks.title_of(@book), author: @book.authors.first&.name, format: @book.format }

      def errors
        # i18n-tasks-use t("offline.errors.evicted")
        # i18n-tasks-use t("offline.errors.gone")
        # i18n-tasks-use t("offline.errors.server")
        # i18n-tasks-use t("offline.errors.space")
        %w[ evicted gone server space ].index_with { |name| t("offline.errors.#{name}") }
      end
  end
end
