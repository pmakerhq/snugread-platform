module Sr
  # Icon and word for a book's read status. Always renders its wrapper (display: contents) so a Turbo
  # Stream can replace it when the status changes; nothing visible without a status.
  class ReadStatusBadgeComponent < ApplicationComponent
    STYLES = { "to_read" => [ nil, "bookmark" ], "reading" => [ "reading", "book-open" ], "read" => [ "success", "check-circle" ] }.freeze

    # percentage: the user's reading progress (0.0-1.0), shown as "Reading, 42%" while reading.
    def initialize(book:, read_status:, percentage: nil)
      @book = book
      @read_status = read_status
      @percentage = percentage
    end

    def call
      tag.span(id: helpers.dom_id(@book, :read_badge), class: "contents") { pill if @read_status }
    end

    private
      def pill
        tone, icon = STYLES.fetch(@read_status.status)
        tag.span(class: class_names("sr-pill self-start", ("sr-pill--#{tone}" if tone))) do
          safe_join([ sr_icon(icon, small: true), label ])
        end
      end

      def label
        return t("read_status.#{@read_status.status}") unless @read_status.reading? && @percentage&.positive?

        t("read_status.reading_percent", percent: helpers.number_to_percentage(@percentage * 100, precision: 0))
      end
  end
end
