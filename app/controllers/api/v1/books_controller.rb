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

      class InvalidUpdatedSince < StandardError; end

      rescue_from InvalidUpdatedSince do
        render_error :unprocessable_content, "invalid_updated_since", "updated_since must be an ISO 8601 time that is not in the future"
      end

      before_action :set_book, only: %i[ show download cover ]

      def index
        server_time = Time.current
        scope = index_scope
        return unless stale?(etag: [ scope.maximum(:updated_at), scope.count, params.permit(:updated_since, :cursor, :per_page, :library_id).to_h.compact_blank ],
                             last_modified: scope.maximum(:updated_at))

        @server_time = server_time
        @books = paginate(scope)
      end

      def show
        stale?(etag: @book, last_modified: @book.updated_at)
      end

      def download
        path = file_path
        return render_error :not_found, "not_found", "File not available" unless path

        return unless stale?(etag: @book.checksum)

        send_range_file path
      end

      def cover
        return render_error :not_found, "not_found", "Book has no cover" unless @book.cover.attached?

        target = case params[:size].presence || "full"
        when "full" then @book.cover
        when "thumb" then @book.cover.variant(:thumb)
        else return render_error :unprocessable_content, "unprocessable", "size must be thumb or full"
        end
        expires_in 1.day
        redirect_to rails_storage_proxy_url(target), allow_other_host: true
      end

      private
        def set_book
          @book = Book.includes(:series, :tags, book_authors: :author, cover_attachment: :blob).find(params[:id])
        end

        def index_scope
          scope = Book.includes(:series, :tags, book_authors: :author, cover_attachment: :blob).order(:updated_at, :id)
          scope = scope.where(library_id: params[:library_id]) if params[:library_id].present?
          if params[:updated_since].present?
            scope.where(Book.arel_table[:updated_at].gt(updated_since))
          else
            scope.ready.where(removed_at: nil)
          end
        end

        def updated_since
          time = Time.iso8601(params[:updated_since].to_s)
          raise ArgumentError, "in the future" if time > Time.current

          time
        rescue ArgumentError
          raise InvalidUpdatedSince
        end

        # Real path of the file, nil when removed, missing, or resolving outside the library root (e.g. a retargeted symlink).
        def file_path
          return if @book.removed_at?

          path = Library.resolve(@book.absolute_path)
          path.to_s if path.file? && Library.inside?(path, Library.resolve(@book.library.path))
        end

        # Rails' send_file ignores Range; Rack::Files implements it. A whole file keeps its to_path body, so Rack::Sendfile (Thruster) can still serve it.
        def send_range_file(path)
          status, headers, body = Rack::Files.new(File.dirname(path)).call(request.env.merge("PATH_INFO" => "/#{Rack::Utils.escape_path(File.basename(path))}"))
          headers.each { |name, value| response.headers[name] = value }
          response.headers["Content-Type"] = MIME_TYPES.fetch(@book.format)
          response.headers["Content-Disposition"] = ActionDispatch::Http::ContentDisposition.format(disposition: "attachment", filename: download_name)
          self.status = status
          self.response_body = body
        end

        def download_name
          author = @book.authors.first&.name
          base = [ @book.title.presence || File.basename(@book.relative_path, ".*"), author ].compact.join(" - ")
          "#{base.gsub(%r{[/\\:*?"<>|\p{Cntrl}]}, "_").strip}.#{@book.format}"
        end
    end
  end
end
