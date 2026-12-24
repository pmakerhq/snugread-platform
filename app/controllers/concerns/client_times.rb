# Times given by a device for what it did offline, in ISO 8601. The clock of a device can be wrong: a time is kept
# between the arrival of the book and now, so nothing is ever dated in the future.
module ClientTimes
  extend ActiveSupport::Concern

  class Invalid < StandardError; end

  MAX_TRAIL = 500

  private
    def client_time(value, book)
      return if value.blank?

      [ [ Time.iso8601(value.to_s), book.created_at ].max, Time.current ].min
    rescue ArgumentError
      raise Invalid
    end

    # What ReadingProgress.save_for! needs from a device that may have been offline.
    def offline_reading_params(book)
      { read_at: client_time(params[:read_at], book), known_at: client_time(params[:known_at], book), trail: trail_param(book) }
    end

    # Positions read before the one of the request, for the reading time only: a page number at most, no locator.
    def trail_param(book)
      steps = params[:trail].presence || []
      raise Invalid unless steps.is_a?(Array) && steps.size <= MAX_TRAIL

      steps.map { |step| trail_step(step, book) }.sort_by { _1[:read_at] }
    end

    def trail_step(step, book)
      raise Invalid unless step.is_a?(ActionController::Parameters)

      percentage, position = step.values_at(:percentage, :position)
      read_at = client_time(step[:read_at], book)
      raise Invalid unless read_at && percentage.is_a?(Numeric) && percentage.between?(0, 1) && (position.nil? || position.is_a?(Integer))

      { read_at:, percentage:, locator: { "locations" => { "position" => position } } }
    end
end
