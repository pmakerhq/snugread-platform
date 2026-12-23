module Api
  module V1
    class BooksController < BaseController
      MIME_TYPES = {
        "epub" => "application/epub+zip", "pdf" => "application/pdf", "cbz" => "application/vnd.comicbook+zip",
        "cbr" => "application/vnd.comicbook-rar", "mobi" => "application/x-mobipocket-ebook", "azw3" => "application/vnd.amazon.ebook"
      }.freeze

      self.default_rate_limit = false
      api_rate_limit to: 600, name: "read", only: %i[ index show cover ]
      api_rate_limit to: 60, name: "download", only: :download
      api_rate_limit to: 120, name: "write", only: %i[ update destroy ]

      include RangeFileSending

      class InvalidUpdatedSince < StandardError; end

      rescue_from InvalidUpdatedSince do
        render_error :unprocessable_content, "invalid_updated_since", "updated_since must be an ISO 8601 time that is not in the future"
      end

      before_action :require_admin, only: %i[ update destroy ]
      before_action :set_book, only: %i[ show update download cover ]

      def index
        server_time = Time.current
        scope = index_scope
        # Without the includes: on a relation that preloads, count and maximum join every association.
        books = scope.except(:includes)
        latest = books.maximum(:updated_at)
        return unless stale?(etag: [ latest, books.count, params.permit(:updated_since, :cursor, :per_page, :library_id).to_h.compact_blank ],
                             last_modified: latest)

        @server_time = server_time
        @books = paginate(scope)
      end

      def show
        stale?(etag: @book, last_modified: @book.updated_at)
      end

      # Generated clients send null for the fields they leave out, so null means unchanged and an empty value clears.
      def update
        form = Books::MetadataForm.new(@book)
        form.assign_attributes(metadata_params)
        if form.save
          set_book
          render :show
        else
          render_error :unprocessable_content, "unprocessable", form.errors.full_messages.to_sentence, details: form.errors.to_hash
        end
      end

      # Moves the file to the trash; clients see a tombstone on their next sync.
      def destroy
        Trash.move!(Book.listable.find(params[:id]), by: Current.user)
        head :no_content
      rescue Trash::Refused => e
        render_error :forbidden, "read_only_library", e.message
      rescue FileBackups::Error, SystemCallError => e
        render_error :unprocessable_content, "unprocessable", e.message
      end

      def download
        path = @book.readable_path
        return render_error :not_found, "not_found", "File not available" unless path

        return unless stale?(etag: @book.checksum)

        send_range_file path, type: MIME_TYPES.fetch(@book.format), disposition: "attachment", filename: download_name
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

        def metadata_params
          attributes = params.permit(:title, :sort_title, :language, :publisher, :published_on, :isbn, :description, :series_name, :series_position,
                                     subjects: [], unlock: [], authors: %i[ name role ]).to_h.compact.symbolize_keys
          subjects = attributes.delete(:subjects)
          attributes[:tag_list] = subjects.join(",") if subjects
          attributes[:authors] = attributes[:authors].filter_map { |author| author_attributes(author) } if attributes[:authors]
          attributes
        end

        def author_attributes(author)
          name = author["name"].to_s.squish
          { name: name, role: author["role"].presence || "author" } if name.present?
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

        def download_name
          author = @book.authors.first&.name
          base = [ @book.title.presence || File.basename(@book.relative_path, ".*"), author ].compact.join(" - ")
          "#{base.gsub(%r{[/\\:*?"<>|\p{Cntrl}]}, "_").strip}.#{@book.format}"
        end
    end
  end
end
