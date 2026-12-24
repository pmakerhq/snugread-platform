module Reader
  # The toasts of a reader page, and what its controllers draw without the server: a conflict between two devices, an expired
  # session, the bookmarks and highlights that wait to be sent. Its content is a toast shown on opening, instead of
  # "Continued from". See docs/decisions/0006-offline-reading.md.
  class OfflineComponent < ApplicationComponent
    def initialize(book:, progress:, device_name:)
      @book = book
      @progress = progress
      @device_name = device_name
    end

    private
      attr_reader :book, :progress

      def continued_from_other_device? = progress&.device_name.present? && progress.device_name != @device_name

      def position
        return unless progress

        progress.slice(:locator, :device_name).merge(percentage: progress.percentage.to_f, read_at: progress.read_at.iso8601(3))
      end

      # {name} is filled in by the offline-reading controller.
      def place(*names) = names.index_with { |name| "{#{name}}" }

      def color_labels = Annotation.colors.keys.index_with { |color| t("annotations.highlight_label", color: t("annotations.colors.#{color}")) }
  end
end
