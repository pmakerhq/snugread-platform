module Books
  # Pages of a CBZ / CBR book for the comic reader, one image per request.
  # Pages are addressed by number, never by entry name.
  class PagesController < ApplicationController
    before_action :set_archive
    # Errno::ENOENT: the file was moved or removed (organizer, rescan) after the readable_path check.
    rescue_from Comics::Archive::PageNotFound, ActiveRecord::RecordNotFound, Errno::ENOENT do
      head :not_found
    end
    rescue_from Extractors::UnreadableFile do |error|
      render json: { error: error.key, message: t("reader.comic.errors.#{error.key}", default: error.message) }, status: :unprocessable_content
    end

    def index
      pages = @archive.pages.map { |page| page.slice(:number, :name, :width, :height).merge(url: book_page_path(@book, page[:number])) }
      render json: { count: pages.size, pages:, settings: ComicSetting.for(user: Current.user, book: @book) }
    end

    def show
      @archive.count # raises for an unreadable archive before the cache check
      return cache_forever unless stale?(etag: [ @book.checksum, params[:number] ], public: false)

      bytes = @archive.page(params[:number])
      type = Marcel::MimeType.for(StringIO.new(bytes))
      raise Comics::Archive::PageNotFound unless Extractors::ComicArchive::IMAGE_TYPES.include?(type)

      cache_forever
      send_data bytes, type:, disposition: :inline
    end

    private
      # A page is addressed by checksum + number: its bytes never change.
      def cache_forever = expires_in(365.days, public: false, immutable: true)

      def set_archive
        @book = Book.browsable.comics.find(params[:book_id])
        @archive = Comics::Archive.new(@book)
      end
  end
end
