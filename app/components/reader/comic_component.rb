module Reader
  # Comic reader body (CBZ, CBR): toolbar with the mode and fit toggles, page stage, page slider.
  # Pages are fetched by reader_comic_controller from Books::PagesController.
  class ComicComponent < ApplicationComponent
    def initialize(book:)
      @book = book
    end
  end
end
