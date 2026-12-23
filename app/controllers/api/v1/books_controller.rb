module Api
  module V1
    class BooksController < BaseController
      MIME_TYPES = {
        "epub" => "application/epub+zip", "pdf" => "application/pdf", "cbz" => "application/vnd.comicbook+zip",
        "cbr" => "application/vnd.comicbook-rar", "mobi" => "application/x-mobipocket-ebook", "azw3" => "application/vnd.amazon.ebook"
      }.freeze

      self.default_rate_limit = false
      api_rate_limit to: 600, name: "read", except: :download
      api_rate_limit to: 60, name: "download", only: :download

      include RangeFileSending
      include BookListing
      include IncrementalSync

      before_action :set_book, only: %i[ show download cover ]

      def index
        server_time = Time.current
        scope = index_scope
        latest = scope.maximum(:updated_at)
        return unless stale?(etag: [ latest, scope.count, params.permit(:updated_since, :cursor, :per_page, :library_id).to_h.compact_blank ],
                             last_modified: latest)

        @server_time = server_time
        @books = paginate(scope)
      end

      # The filters and sorts of the web book list.
      def filter
        rejected = BookFilter.rejected_keys(params)
        return render_invalid(rejected) if rejected.any?

        render_books BookFilter.new(params).to_relation
      end

      def show
        stale?(etag: @book, last_modified: @book.updated_at)
      end

      def download
        path = @book.readable_path
        return render_error :not_found, "not_found", I18n.t("api.errors.file_unavailable") unless path

        return unless stale?(etag: @book.checksum)

        send_range_file path, type: MIME_TYPES.fetch(@book.format), disposition: "attachment", filename: download_name
      end

      def cover
        return render_error :not_found, "not_found", I18n.t("api.errors.no_cover") unless @book.cover.attached?

        target = case params[:size].presence || "full"
        when "full" then @book.cover
        when "thumb" then @book.cover.variant(:thumb)
        else return render_error :unprocessable_content, "unprocessable", I18n.t("api.errors.invalid_size")
        end
        expires_in 1.day
        redirect_to rails_storage_proxy_url(target), allow_other_host: true
      end

      private
        def set_book
          @book = Book.with_api_data.find(params[:id])
        end

        def index_scope
          scope = Book.with_api_data.order(:updated_at, :id)
          scope = scope.where(library_id: params[:library_id]) if params[:library_id].present?
          if (since = updated_since)
            scope.changed_since(since)
          else
            scope.ready.where(removed_at: nil)
          end
        end

        def download_name
          author = @book.authors.first&.name
          base = [ @book.title.presence || File.basename(@book.relative_path, ".*"), author ].compact.join(" - ")
          "#{base.gsub(%r{[/\\:*?"<>|\p{Cntrl}]}, "_").strip}.#{@book.format}"
        end
    end
  end
end
