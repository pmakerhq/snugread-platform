# One duplicate group: its members side by side and the actions to resolve it.
class DuplicateGroupComponent < ApplicationComponent
  def initialize(group:, turbo: true)
    @group = group
    @turbo = turbo
  end

  private
    attr_reader :group

    def members = @members ||= group.books.includes(:library, :authors, cover_attachment: :blob).order(:id).to_a
    def form_data = @turbo ? {} : { turbo: false }
    def kept?(book) = group.resolution_kept? && group.kept_book_id == book.id
    def duplicate?(book) = group.resolution_kept? && !kept?(book)
    def title_for(book) = book.title.presence || File.basename(book.relative_path)

    def reason
      if group.same_file?
        t("duplicate_group_component.reasons.same_file")
      elsif group.isbn?
        t("duplicate_group_component.reasons.isbn", isbn: group.match_key.delete_prefix(DuplicateGroup::ISBN_PREFIX))
      else
        t("duplicate_group_component.reasons.title")
      end
    end
end
