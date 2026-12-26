module Api
  module V1
    # One action on up to 100 books, run by BulkOperationJob; show is what clients poll.
    class BulkOperationsController < BaseController
      api_rate_limit to: 20, name: "bulk", only: :create

      def show
        @bulk_operation = Current.user.bulk_operations.find(params[:id])
      end

      def create
        operation = params[:operation].to_s
        return forbidden(I18n.t("api.errors.admins_only")) if operation.in?(BulkOperation::ADMIN_ACTIONS) && !Current.user.admin?

        missing = missing_fields(operation)
        return unprocessable(I18n.t("api.errors.missing_values", names: missing.to_sentence), details: missing.index_with { [ I18n.t("api.errors.required") ] }) if missing.any?

        @bulk_operation = BulkOperation.build_for(Current.user, operation, attributes)
        return unprocessable(@bulk_operation.errors.messages.values.flatten.to_sentence, details: error_details) unless @bulk_operation.save

        BulkOperationJob.perform_later(@bulk_operation)
        render :show, status: :accepted
      end

      private
        # As the web form sends them, which is how BulkOperationJob reads them.
        def attributes
          @attributes ||= params.permit(:series_name, :number, :language, :collection_id, :library_id, authors: [], tags: [], book_ids: []).to_h.compact.tap do |fields|
            fields["authors"] = fields["authors"].join("\n") if fields["authors"]
            fields["tags"] = fields["tags"].join(",") if fields["tags"]
            fields["number"] = "1" if fields["number"] == true
            fields["collection_id"] = fields["collection_id"].to_s if fields["collection_id"]
            fields["library_id"] = fields["library_id"].to_s if fields["library_id"]
          end
        end

        # A field left out would clear the value of every book: clearing takes an explicit empty value.
        def missing_fields(operation) = BulkOperation::PARAMS.fetch(operation, []) - %w[ number ] - attributes.keys

        def error_details = @bulk_operation.errors.to_hash.transform_keys { _1 == :action ? :operation : _1 }
    end
  end
end
