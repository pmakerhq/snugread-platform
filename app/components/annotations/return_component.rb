module Annotations
  # One highlight that comes back, with its two answers. Once answered, says what happens next in the same place.
  class ReturnComponent < ItemComponent
    LENGTH = 400

    # focus: rendered in answer to a button, which is gone: the focus goes to what replaces it.
    def initialize(highlight_return:, focus: false)
      super(annotation: highlight_return.annotation)
      @return = highlight_return
      @focus = focus
    end

    def dom_id = "returning_#{annotation.id}"

    # What happens next, in words; nil without an answer.
    def answer
      return I18n.t("highlights.returning.dismissed") if @return.dismissed_at?

      I18n.t("highlights.returning.kept", date: I18n.l(@return.due_on, format: I18n.t("highlights.returning.date"))) if @return.due_on
    end

    private
      def excerpt = annotation.text.squish.truncate(LENGTH, separator: " ")
      def title = book.title.presence || File.basename(book.relative_path, ".*")
      def authors = book.authors.map(&:name).to_sentence
  end
end
