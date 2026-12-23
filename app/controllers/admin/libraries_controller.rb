module Admin
  class LibrariesController < BaseController
    before_action :set_library, only: %i[ show edit update destroy ]

    def index
      @libraries = Library.order(:name)
    end

    def show
    end

    def new
      @library = Library.new(kind: :managed)
    end

    def create
      @library = Library.new(params.expect(library: %i[ name kind path writable ]))
      if @library.save
        redirect_to admin_library_path(@library), notice: t(".created")
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      permitted = @library.external? ? %i[ name writable ] : %i[ name ]
      if @library.update(params.expect(library: permitted))
        redirect_to admin_library_path(@library), notice: t(".updated")
      else
        render :edit, status: :unprocessable_entity
      end
    end

    # Database records only: files are never removed.
    def destroy
      @library.destroy_with_books!
      redirect_to admin_libraries_path, notice: t(".destroyed")
    end

    private
      def set_library
        @library = Library.find(params[:id])
      end
  end
end
