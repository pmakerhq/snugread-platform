module Api
  module V1
    class DefinitionsController < BaseController
      def index
        @lookup = Dictionaries::Lookup.new(params[:word], book: Book.browsable.find(params[:book_id]))
        render_error :unprocessable_content, "invalid_word", I18n.t("api.errors.invalid_word", max: Dictionaries::Lookup::MAX_LENGTH) unless @lookup.valid?
      end
    end
  end
end
