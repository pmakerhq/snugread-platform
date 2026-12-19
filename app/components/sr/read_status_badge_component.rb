module Sr
  # Icon and word for a book's read status. Always renders its wrapper (display: contents) so a Turbo
  # Stream can replace it when the status changes; nothing visible without a status.
  class ReadStatusBadgeComponent < ApplicationComponent
    STYLES = { "to_read" => [ nil, "bookmark" ], "reading" => [ "reading", "book-open" ], "read" => [ "success", "check-circle" ] }.freeze

    def initialize(book:, read_status:)
      @book = book
      @read_status = read_status
    end

    def call
      tag.span(id: helpers.dom_id(@book, :read_badge), class: "contents") { pill if @read_status }
    end

    private
      def pill
        tone, icon = STYLES.fetch(@read_status.status)
        tag.span(class: class_names("sr-pill self-start", ("sr-pill--#{tone}" if tone))) do
          safe_join([ sr_icon(icon, small: true), t("read_status.#{@read_status.status}") ])
        end
      end
  end
end
