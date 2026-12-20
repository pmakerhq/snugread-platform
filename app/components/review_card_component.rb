# One AI suggestion in the review queue: the book's current values beside the suggested ones, the
# path its file would move to, and Accept, Edit and Reject. The card itself takes focus for the
# keyboard shortcuts (review_queue_controller.js).
class ReviewCardComponent < ApplicationComponent
  FIELDS = %w[ title authors series series_position language publisher isbn ].freeze

  def initialize(book:)
    @book = book
  end

  # Where the file goes once accepted; nil when its library is read-only and the file stays put.
  def new_path
    return unless book.organizable?

    attributes = book.layout_attributes.merge(
      title: suggestion["title"].presence || book.layout_attributes[:title],
      author: Array(suggestion["authors"]).first || book.layout_attributes[:author],
      series: suggestion["series"].presence || book.series&.name,
      series_position: suggestion["series_position"].presence || book.series_position
    )
    BookLayout.relative_path(**attributes)
  end

  private
    attr_reader :book

    def suggestion = book.ai_suggestion
    def title = book.title.presence || File.basename(book.relative_path, ".*")

    # [field, current, suggested] for the fields the suggestion fills.
    # i18n-tasks-use t("review_card_component.fields.title")
    # i18n-tasks-use t("review_card_component.fields.authors")
    # i18n-tasks-use t("review_card_component.fields.series")
    # i18n-tasks-use t("review_card_component.fields.series_position")
    # i18n-tasks-use t("review_card_component.fields.language")
    # i18n-tasks-use t("review_card_component.fields.publisher")
    # i18n-tasks-use t("review_card_component.fields.isbn")
    def rows
      FIELDS.filter_map do |field|
        suggested = display(field, suggestion[field])
        [ field, current(field), suggested ] if suggested.present?
      end
    end

    def current(field)
      case field
      when "authors" then book.authors.map(&:name).join(", ")
      when "series" then book.series&.name
      when "series_position" then book.series_position_label
      when "language" then book.language.presence && helpers.language_name(book.language)
      else book.public_send(field)
      end
    end

    def display(field, value)
      case field
      when "authors" then Array(value).join(", ")
      when "language" then value.presence && helpers.language_name(value)
      else value
      end
    end

    def differs?(current, suggested) = current.to_s.squish.casecmp(suggested.to_s.squish) != 0

    def confirmation
      if (source = suggestion["confirmed_by"])
        tag.span(safe_join([ helpers.sr_icon("check-badge", small: true), t("review_card_component.confirmed_by", source: t("books.enrichment.source.#{source}")) ]), class: "sr-pill sr-pill--success")
      else
        tag.span(safe_join([ helpers.sr_icon("question-mark-circle", small: true), t("review_card_component.unconfirmed") ]), class: "sr-pill sr-pill--warning")
      end
    end

    # i18n-tasks-use t("review_card_component.confidence.high")
    # i18n-tasks-use t("review_card_component.confidence.medium")
    # i18n-tasks-use t("review_card_component.confidence.low")
    def confidence
      level = suggestion["confidence"].presence_in(%w[ high medium low ]) or return
      tag.span(safe_join([ helpers.sr_icon("sparkles", small: true), t("review_card_component.confidence.#{level}") ]), class: "sr-pill")
    end

    def changes_tag
      tag.span(safe_join([ helpers.sr_icon("arrows-right-left", small: true), t("review_card_component.changes") ]), class: "sr-pill sr-pill--info")
    end
end
