module Api
  module V1
    class SeriesController < BaseController
      include BookListing

      before_action :set_series, only: %i[ show books ]
      before_action :refuse_unknown_status, only: :books

      def index
        @series = paginate_by_offset(Series.browsable.order(Arel.sql("sort_name COLLATE NOCASE, id")))
        load_counts_and_covers(@series.map(&:id))
      end

      def show
        load_counts_and_covers([ @record.id ])
      end

      def books
        render_books filter_by_read_status(@record.books.browsable.in_series_order)
      end

      private
        def set_series
          @record = Series.browsable.find(params[:id])
        end

        def load_counts_and_covers(ids)
          @counts = Series.book_counts(ids)
          @first_volumes = Series.first_volumes(ids).with_attached_cover.index_by(&:series_id)
        end
    end
  end
end
