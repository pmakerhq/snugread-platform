module Sr
  # One file of an upload batch. The Stimulus upload controller clones the all_icons variant
  # (every icon present, the matching one visible) and moves it through the states from JSON results.
  class UploadItemComponent < ApplicationComponent
    STATES = { uploading: "arrow-up-tray", done: "check-circle", duplicate: "document-duplicate", error: "exclamation-circle" }.freeze

    def initialize(state: :uploading, name: nil, size: nil, message: nil, href: nil, all_icons: false)
      raise ArgumentError, "unknown state #{state}" unless STATES.key?(state)

      @state = state
      @name = name
      @size = size
      @message = message
      @href = href
      @all_icons = all_icons
    end

    private
      attr_reader :state, :name, :message, :href

      def size_label = (ActiveSupport::NumberHelper.number_to_human_size(@size) if @size)
      def icons = @all_icons ? STATES : STATES.slice(state)
      # The template keeps a hidden link the controller fills once the server names the book.
      def link? = href.present? || @all_icons
  end
end
