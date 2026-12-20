# The `status` browse filter: to_read, reading, read, or none (no status).
module ReadStatusFilter
  extend ActiveSupport::Concern

  FILTERS = %w[ to_read reading read none ].freeze

  private
    def filter_by_read_status(books)
      @status = params[:status].to_s.presence_in(FILTERS)
      # Failed books cannot be read, so they never match a read status.
      @status ? books.merge(Book.browsable).with_read_status(Current.user, @status) : books
    end
end
