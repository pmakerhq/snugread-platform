module Reader
  # Comic reader body (CBZ, CBR): toolbar with bookmarks, display settings and the page layout panel, page stage,
  # page slider. Pages are fetched by reader_comic_controller from Books::PagesController.
  class ComicComponent < ApplicationComponent
    def initialize(book:, bookmarks:, progress:, resume_locator:, resume_percentage:, user:, device_name:)
      @book = book
      @bookmarks = bookmarks
      @progress = progress
      @resume_locator = resume_locator
      @resume_percentage = resume_percentage
      @user = user
      @device_name = device_name
    end

    def continued_from_other_device?
      @progress&.device_name.present? && @progress.device_name != @device_name
    end
  end
end
