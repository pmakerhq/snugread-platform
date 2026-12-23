module Koreader
  class ProgressesController < BaseController
    DOCUMENT = /\A[A-Za-z0-9_]{1,64}\z/

    before_action :check_document

    # An unknown document answers 200 with an empty object: KOReader says it found no progress.
    def show
      position = KoreaderPosition.latest(user: credential.user, document: params[:document])
      return render json: {} unless position

      render json: { document: position.document, progress: position.progress, percentage: position.percentage,
                     device: position.device, device_id: position.device_id, timestamp: position.updated_at.to_i }.compact
    end

    def update
      percentage = Float(params[:percentage], exception: false)
      return refuse(:invalid_request) unless percentage&.finite?

      position = KoreaderPosition.push!(user: credential.user, document: params[:document], percentage: percentage.clamp(0, 1),
        progress: params[:progress].to_s, device: params[:device].to_s, device_id: params[:device_id]&.to_s)
      render json: { document: position.document, timestamp: position.updated_at.to_i }
    end

    private
      def check_document
        document = params[:document]
        return refuse(:missing_document) unless document.is_a?(String) && document.present?

        refuse :unservable_document unless document.match?(DOCUMENT)
      end
  end
end
