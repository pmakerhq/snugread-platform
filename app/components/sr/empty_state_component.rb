module Sr
  # A calm, centered message when there is nothing to show yet: a Heroicon in a tinted disc, a title, one sentence
  # and one action (the block). See docs/design-system/components/EmptyState.md.
  class EmptyStateComponent < ApplicationComponent
    ART = { book_stack: "rectangle-stack", search: "magnifying-glass", open_book: "book-open", lamp: "light-bulb" }.freeze

    def initialize(title:, text: nil, art: :book_stack, size: :page, heading: :h2, **html_options)
      raise ArgumentError, "unknown art #{art}" unless ART.key?(art)

      @title = title
      @text = text
      @art = art
      @size = size
      @heading = heading
      @html_options = html_options
    end

    def call
      tag.div(**@html_options, class: class_names("sr-empty", @html_options[:class])) do
        safe_join([
          (tag.span(sr_icon(ART.fetch(@art)), class: "sr-empty__art", "aria-hidden": true) if @size == :page),
          content_tag(@heading, @title, class: "sr-empty__title"),
          (tag.p(@text, class: "sr-empty__text") if @text.present?),
          content
        ].compact)
      end
    end
  end
end
