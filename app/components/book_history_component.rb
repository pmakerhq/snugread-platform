# A book's metadata history (BookChange) on its page, for admins: what changed, from what to what,
# which source wrote it, and the file backups those changes can be undone from.
class BookHistoryComponent < ApplicationComponent
  LIMIT = 30

  def initialize(book:)
    @book = book
  end

  def render? = changes.any?

  private
    attr_reader :book

    def changes = @changes ||= book.book_changes.limit(LIMIT).to_a

    # Backups taken before these changes were written into the file, newest first.
    def backups
      ids = changes.filter_map(&:file_backup_id).uniq
      book.file_backups.where(id: ids, reason: "write_back").order(created_at: :desc)
    end

    # i18n-tasks-use t("book_history_component.sources.file")
    # i18n-tasks-use t("book_history_component.sources.path")
    # i18n-tasks-use t("book_history_component.sources.user")
    def source_label(source)
      key = "book_history_component.sources.#{source}"
      I18n.exists?(key) ? t(key) : t("books.enrichment.source.#{source}", default: source)
    end

    # i18n-tasks-use t("review_card_component.fields.description")
    # i18n-tasks-use t("review_card_component.fields.published_on")
    # i18n-tasks-use t("review_card_component.fields.tags")
    def field_label(field) = t("review_card_component.fields.#{field}")
end
