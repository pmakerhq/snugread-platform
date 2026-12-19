module ReadingLists
  # "Up next in <list>: <book>" for each of the user's reading lists containing the book.
  # Renders nothing when the book is the last item of every list, or in none.
  class UpNextComponent < ApplicationComponent
    def initialize(user:, book:)
      @user = user
      @book = book
    end

    def offers
      @offers ||= @user.reading_lists.joins(:reading_list_items).where(reading_list_items: { book_id: @book.id })
                     .order(Arel.sql("reading_lists.name COLLATE NOCASE, reading_lists.id")).filter_map do |list|
        item = list.next_after(@book)
        [ list, item.book ] if item
      end
    end

    def render? = offers.any?

    def call
      tag.ul(safe_join(offers.map { |list, book| offer(list, book) }), class: "flex flex-col gap-2")
    end

    private
      def offer(list, book)
        list_link = link_to(list.name, helpers.reading_list_path(list), class: "sr-link")
        book_link = link_to(book.title, helpers.book_path(book), class: "sr-link font-semibold")
        tag.li(safe_join([ helpers.sr_icon("forward", small: true), tag.span(t("reading_lists.up_next.line_html", list: list_link, book: book_link)) ], " "), class: "flex items-center gap-2")
      end
  end
end
