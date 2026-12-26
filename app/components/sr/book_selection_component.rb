module Sr
  # Wraps book grids or lists in a selection mode: a checkbox per book (Sr::BookSelectCheckboxComponent), "select
  # all on this page", and a sticky action bar. The bar's dialogs post to BulkOperationsController; the
  # bulk-selection Stimulus controller copies the checked ids into each dialog form.
  class BookSelectionComponent < ApplicationComponent
    def initialize(user:, count:)
      @user = user
      @count = count
    end

    def admin? = @user.admin?

    # "Identify with AI": admins, once AI identification is on.
    def identify? = admin? && Setting.ai_identification?

    def collections = @collections ||= @user.collections.order(Arel.sql("name COLLATE NOCASE, id")).to_a

    # Where books can move: every library SnugRead may write to.
    def libraries = @libraries ||= Library.order(Arel.sql("name COLLATE NOCASE, id")).select(&:writable?)

    # Series names offered as suggestions in the "set series" dialog.
    def series_names = Series.order(Arel.sql("sort_name COLLATE NOCASE")).limit(1000).pluck(:name)

    def language_options
      names = begin
        I18nData.languages(I18n.locale.to_s.upcase)
      rescue I18nData::NoTranslationAvailable
        I18nData.languages("EN")
      end
      names.map { |code, name| [ name, code.downcase ] }.sort_by { _1.first.downcase }
    end

    PLURALS = { selected: "bulk_operations.bar.selected", remove: "bulk_operations.remove.submit", summary: "bulk_operations.remove.summary" }.freeze

    # Singular and plural forms handed to the Stimulus controller, which only knows the count
    # ("%{count}" stands for it in the plural form).
    def values
      PLURALS.each_with_object(bulk_selection_more_value: t("bulk_operations.remove.more")) do |(name, key), data|
        data[:"bulk_selection_#{name}_one_value"] = t(key, count: 1)
        data[:"bulk_selection_#{name}_other_value"] = t(key, count: 2).sub("2", "%{count}")
      end
    end

    def form_id(name) = "bulk-form-#{name}"

    def modal_id(name) = "bulk-modal-#{name}"

    # The actions offered in the phone "More" menu, in the bar's order; each opens the dialog of the same name.
    def actions
      all = { series: "queue-list", authors: "user", language: "language", tags: "tag", identify: "sparkles", collection: "folder-plus", move: "folder-open", remove: "trash" }
      all.delete(:identify) unless identify?
      admin? ? all : all.slice(:collection)
    end

    def form_options(name)
      { id: form_id(name), data: { action: "turbo:submit-end->bulk-selection#submitted" } }
    end
  end
end
