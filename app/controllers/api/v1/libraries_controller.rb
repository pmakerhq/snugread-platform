module Api
  module V1
    class LibrariesController < BaseController
      def index
        @libraries = paginate(Library.order(:name, :id))
      end
    end
  end
end
