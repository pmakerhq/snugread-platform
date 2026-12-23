module Api
  module V1
    class DuplicateGroupsController < BaseController
      # Every group brings all its books.
      MAX_GROUPS = 50

      before_action :require_admin
      before_action :set_group, except: :index
      before_action :set_book, only: %i[ keep keep_only ]

      def index
        return render_invalid(%w[ resolution ]) unless params[:resolution].presence.in?([ nil, "open", "resolved" ])

        groups = params[:resolution] == "resolved" ? DuplicateGroup.not_resolution_open : DuplicateGroup.resolution_open
        @groups = paginate(groups.order(updated_at: :desc, id: :desc))
      end

      def show
      end

      def keep
        @group.keep!(@book, Current.user)
        render :show
      end

      def keep_only
        @trashed, @skipped = @group.keep_only!(@book, Current.user)
      end

      def ignore
        @group.ignore!(Current.user)
        render :show
      end

      def reopen
        @group.reopen!
        render :show
      end

      private
        def set_group
          @group = DuplicateGroup.find(params[:id])
        end

        def set_book
          @book = @group.books.find_by(id: params[:book_id])
          unprocessable I18n.t("api.errors.not_in_group") unless @book
        end

        def per_page = [ super, MAX_GROUPS ].min
    end
  end
end
