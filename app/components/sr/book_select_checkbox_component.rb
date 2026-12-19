module Sr
  # The checkbox of one book inside Sr::BookSelectionComponent. Its title and library mode feed the remove dialog.
  class BookSelectCheckboxComponent < ApplicationComponent
    def initialize(book:, class_name: nil)
      @book = book
      @class_name = class_name
    end

    def call
      tag.label(class: class_names("sr-check", @class_name || "sr-book-select__check")) do
        safe_join([ tag.input(type: "checkbox", value: @book.id, data: { checkbox_select_all_target: "checkbox", bulk_selection_target: "checkbox",
                                                                          title: title, read_only: !@book.library.writable? }),
                    tag.span(t("sr.book_select.select", title: title), class: "sr-sr-only") ])
      end
    end

    private
      def title = @book.title.presence || File.basename(@book.relative_path, ".*")
  end
end
