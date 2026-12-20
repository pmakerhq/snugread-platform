# One duplicate group: its members side by side and the actions to resolve it.
class DuplicateGroupComponent < ApplicationComponent
  def initialize(group:, turbo: true)
    @group = group
    @turbo = turbo
  end

  COMPARED = %i[ title authors series language publisher year format size length cover ].freeze

  private
    attr_reader :group

    def members = @members ||= group.books.includes(:library, :series, :authors, cover_attachment: :blob).order(:id).to_a
    def form_data = @turbo ? {} : { turbo: false }
    def kept?(book) = group.resolution_kept? && group.kept_book_id == book.id
    def duplicate?(book) = group.resolution_kept? && !kept?(book)
    def title_for(book) = book.title.presence || File.basename(book.relative_path)
    # Other members "Keep only this one" moves to the trash, and those a read-only library keeps.
    def trashable(book) = members.select { it.id != book.id && it.library.writable? }
    def read_only_others(book) = members.select { it.id != book.id && !it.library.writable? }

    # Fields that are not the same in every member, marked "Differs" on each card.
    def differs?(field)
      @differing ||= COMPARED.select { |name| members.map { |book| compared_value(book, name) }.uniq.size > 1 }
      @differing.include?(field)
    end

    # Optional rows are shown on every card as soon as one member has a value.
    def show?(field) = members.any? { |book| compared_value(book, field).present? }

    def compared_value(book, field)
      case field
      when :title then title_for(book)
      when :authors then book.authors.map(&:name).sort
      when :series then book.series && [ book.series_id, book.series_position ]
      when :year then book.published_on&.year
      when :size then book.file_size
      when :length then [ book.page_count, book.word_count ].compact.presence
      when :cover then book.cover.attached? ? book.cover.blob.checksum : nil
      else book.public_send(field)
      end
    end

    def differs_tag
      tag.span(safe_join([ helpers.sr_icon("arrows-right-left", small: true), t("duplicate_group_component.differs") ]), class: "sr-pill sr-pill--info")
    end

    # [field, value, mono]: a blank value reads "Not set" so the same row lines up on every card.
    # i18n-tasks-use t("duplicate_group_component.fields.series")
    # i18n-tasks-use t("duplicate_group_component.fields.language")
    # i18n-tasks-use t("duplicate_group_component.fields.publisher")
    # i18n-tasks-use t("duplicate_group_component.fields.year")
    # i18n-tasks-use t("duplicate_group_component.fields.format")
    # i18n-tasks-use t("duplicate_group_component.fields.size")
    # i18n-tasks-use t("duplicate_group_component.fields.length")
    # i18n-tasks-use t("duplicate_group_component.fields.cover")
    # i18n-tasks-use t("duplicate_group_component.fields.library")
    # i18n-tasks-use t("duplicate_group_component.fields.path")
    # i18n-tasks-use t("duplicate_group_component.cover_present")
    # i18n-tasks-use t("duplicate_group_component.cover_missing")
    def rows(book)
      [
        ([ :series, series_label(book) ] if show?(:series)),
        ([ :language, book.language.presence && helpers.language_name(book.language) ] if show?(:language)),
        ([ :publisher, book.publisher ] if show?(:publisher)),
        ([ :year, book.published_on&.year ] if show?(:year)),
        [ :format, book.format.upcase ],
        [ :size, helpers.number_to_human_size(book.file_size) ],
        ([ :length, render(BookLengthComponent.new(book: book)) ] if show?(:length)),
        ([ :cover, t(book.cover.attached? ? "duplicate_group_component.cover_present" : "duplicate_group_component.cover_missing") ] if differs?(:cover)),
        [ :library, book.library.name ],
        [ :path, helpers.sr_path(book.relative_path), true ]
      ].compact
    end

    def series_label(book)
      return unless book.series

      position = book.series_position_label
      position ? t("duplicate_group_component.series_position", series: book.series.name, position: position) : book.series.name
    end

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
