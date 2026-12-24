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
    @closest = params[:closest].present? || (@pagy.page == 1 && describes_a_book?)
  rescue ActiveRecord::StatementInvalid => e
    # The sanitizer should make this impossible; never a 500 for a search box.
    raise unless e.message.match?(/fts5/i)

    Rails.logger.warn("Search syntax error for #{expression.inspect}: #{e.message}")
    @books = []
  end

  # Turbo Frame of the results: a model may take a few seconds, the exact results never wait for it.
  def closest
    @query = params[:q].to_s.squish
    @search = Search::Closest.new(@query, user: Current.user)
  end

  private
    # The exact words are not enough: none found, or a sentence that is not the title of the first book found.
    def describes_a_book?
      return @query.exclude?('"') && (@query.include?(" ") || Setting.search_by_meaning?) if @books.empty?

      Search::Closest.description?(@query) && normalize(@books.first.title).exclude?(normalize(@query))
    end

    def normalize(text) = I18n.transliterate(text.to_s, locale: :en).downcase
end
