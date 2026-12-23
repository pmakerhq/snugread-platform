module Reader
  # "Page layout" panel of the comic reader: pages, direction, fit and the shift of facing pages. It leaves the page
  # visible, since every choice applies at once. reader_comic_controller.js checks the current values and saves them.
  class ComicLayoutComponent < ApplicationComponent
    CHOICES = { layout: ComicSetting::LAYOUTS, direction: ComicSetting::DIRECTIONS, fit: %w[ height width ] }.freeze

    def initialize(book:)
      @book = book
    end
  end
end
