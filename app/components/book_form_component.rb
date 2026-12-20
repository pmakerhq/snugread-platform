# The metadata and cover editor of one book (admin only). The cover has its own forms: it is saved
# on its own, so it sits beside the metadata form, never inside it.
class BookFormComponent < ApplicationComponent
  # Fields shown with a lock: form attribute => the name kept in Book#locked_fields.
  LOCK_NAMES = { tag_list: "tags", series_name: "series" }.freeze

  # from_review: the form was prefilled from an AI suggestion; saving it answers the review.
  def initialize(book:, form:, cover_errors: [], from_review: false)
    @book = book
    @form = form
    @cover_errors = cover_errors
    @from_review = from_review
  end

  private
    def title = @book.title.presence || File.basename(@book.relative_path, ".*")

    # Language names in the reader's locale; a stored code outside the list stays selectable.
    def language_names
      I18nData.languages(I18n.locale.to_s.upcase)
    rescue I18nData::NoTranslationAvailable
      I18nData.languages("EN")
    end

    def language_options
      choices = language_names.map { |code, name| [ name, code.downcase ] }.sort_by { _1.first.downcase }
      choices += [ [ @form.language, @form.language ] ] if @form.language.present? && choices.none? { _1.last == @form.language }
      choices
    end

    def locked?(attribute) = @book.locked_fields.include?(LOCK_NAMES.fetch(attribute, attribute.to_s))

    def error(attribute) = @form.errors[attribute].first

    def describedby(attribute) = ("book_#{attribute}_error" if error(attribute))

    def authors = @form.authors.presence || [ { name: nil, role: "author" } ]
end
