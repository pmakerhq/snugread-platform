module Api
  module V1
    class ProblemFilesController < BaseController
      api_rate_limit to: 5, name: "retry_all", only: :retry_all

      before_action :require_admin

      def index
        @books = paginate(problem_files.includes(:library).with_api_data.order(updated_at: :desc, id: :desc))
      end

      # A book that is already queued is not queued twice: the answer is its current state.
      def retry
        Book.find(params[:id]).retry_analysis
        @book = Book.with_api_data.find(params[:id])
        render "api/v1/books/show", status: :accepted
      end

      def retry_all
        render json: { queued_count: problem_files.retry_analyses }, status: :accepted
      end

      private
        def problem_files
          params[:library_id].present? ? Library.find(params[:library_id]).books.problem_files : Book.problem_files
        end
    end
  end
end
