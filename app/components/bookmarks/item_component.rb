module Bookmarks
  # One bookmark: a link that opens the book there, rename and delete actions. `editing` swaps the row
  # for the rename form, inside the row's own Turbo Frame.
  class ItemComponent < ApplicationComponent
    delegate :l, :dom_id, to: :helpers

    def initialize(bookmark:, book:, editing: false)
      @bookmark = bookmark
      @book = book
      @editing = editing
    end

    def display_label = @bookmark.label.presence || Bookmark.default_label_for(@bookmark.locator)

    def percent
      progression = @bookmark.locator.dig("locations", "totalProgression")
      "#{(progression * 100).round}%" if progression.is_a?(Numeric)
    end

    # Chapter and percentage under the label: the chapter only when the label is something else.
    def meta
      title = @bookmark.locator["title"].to_s.squish.presence
      [ (title unless title == display_label), percent, l(@bookmark.created_at.to_date, format: :short) ].compact.join(" · ")
    end
  end
end
