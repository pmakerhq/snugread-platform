# One author of the edit form: drag handle, name, role, move and remove buttons. Also rendered as the
# nested-form template (id "NEW_RECORD").
class BookAuthorRowComponent < ApplicationComponent
  def initialize(id:, name: nil, role: "author")
    @id = id
    @name = name
    @role = role
  end

  private
    def role_choices
      codes = Books::MetadataForm::ROLES
      codes += [ @role ] unless codes.include?(@role)
      codes.map { |code| [ t("book_form.roles.#{code}", default: code), code ] }
    end

    def field(attribute) = "book[authors_attributes][#{@id}][#{attribute}]"
end
