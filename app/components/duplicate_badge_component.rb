# "Duplicate" pill for a book whose group was resolved in favour of another book; links to it.
class DuplicateBadgeComponent < ApplicationComponent
  def initialize(kept_book:, href: nil)
    @kept_book = kept_book
    @href = href
  end

  def call
    pill = safe_join([ sr_icon("document-duplicate", small: true), t("duplicate_badge_component.label") ])
    return tag.span(pill, class: "sr-pill sr-pill--warning") unless @href

    link_to(pill, @href, class: "sr-pill sr-pill--warning", title: t("duplicate_badge_component.of", title: @kept_book.title.presence || @kept_book.relative_path))
  end
end
