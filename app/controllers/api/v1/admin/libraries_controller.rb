module Api
  module V1
    module Admin
      class LibrariesController < BaseController
        before_action :set_library, only: %i[ show update destroy ]

        def index
          @libraries = paginate(Library.order(:name, :id))
          count_books
        end

        def show
          count_books
        end

        def create
          @library = Library.new(params.permit(:name, :kind, :path, :writable).compact)
          # Not create!: a folder that cannot be created aborts the save, with the reason in the errors.
          raise ActiveRecord::RecordInvalid, @library unless @library.save

          count_books
          render :show, status: :created
        end

        # The model keeps a managed library writable, whatever is sent.
        def update
          @library.update!(params.permit(:name, :writable).compact)
          count_books
          render :show
        end

        # Database records only: files are never removed. In the background: a large library takes minutes.
        def destroy
          LibraryDeletionJob.perform_later(@library)
          head :accepted
        end

        private
          def set_library
            @library = Library.find(params[:id])
          end

          def count_books
            @book_counts = Book.where(library: @libraries || @library).group(:library_id, :status).count
          end
      end
    end
  end
end
