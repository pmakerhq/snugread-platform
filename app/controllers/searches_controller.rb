class SearchesController < ApplicationController
  include Pagy::Method

  rate_limit to: 60, within: 1.minute, by: -> { Current.user.id }

  def show
    @query = params[:q].to_s.squish
    expression = Search::Query.new(@query).to_fts
    return unless expression

    scope = BookSearchEntry.matching(Book.browsable.with_attached_cover.includes(:authors, :series, :library), expression)
    @pagy, @books = pagy(:offset, scope, limit: 20)
    @snippets = BookSearchEntry.snippets(@books.map(&:id), expression)
  rescue ActiveRecord::StatementInvalid => e
    # The sanitizer should make this impossible; never a 500 for a search box.
    raise unless e.message.match?(/fts5/i)

    Rails.logger.warn("Search syntax error for #{expression.inspect}: #{e.message}")
    @books = []
  end
end
