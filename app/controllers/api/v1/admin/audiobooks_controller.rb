module Api
  module V1
    module Admin
      # Audiobooks found in the libraries that no book has yet.
      class AudiobooksController < BaseController
        def index
          @audiobooks = paginate(Audiobook.attachable.includes(:library).matching(params[:q]).order(:id))
        end
      end
    end
  end
end
