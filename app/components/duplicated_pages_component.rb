# "Duplicated pages" report of a comic book: page numbers with the reason, plain text (never color
# alone). Renders nothing when no page is flagged.
class DuplicatedPagesComponent < ApplicationComponent
  # flags: Books::DuplicatedPages::Flag list of one book.
  def initialize(flags:)
    @flags = flags
  end

  def render?
    @flags.any?
  end

  def call
    tag.section(class: "flex flex-col gap-2", aria: { labelledby: "duplicated-pages-heading" }) do
      safe_join([
        tag.h2(t("duplicated_pages.title"), class: "sr-h3", id: "duplicated-pages-heading"),
        tag.p(t("duplicated_pages.hint"), class: "text-sm text-ink-muted"),
        tag.ul(safe_join(@flags.map { item(_1) }), class: "flex flex-col gap-1")
      ])
    end
  end

  private
    def item(flag)
      reasons = []
      reasons << t("duplicated_pages.repeated") if flag.repeated
      reasons << t("duplicated_pages.recurring", count: flag.volumes) if flag.volumes
      tag.li(safe_join([ tag.strong(t("duplicated_pages.page", number: flag.position)), " · ", reasons.join(", ") ]))
    end
end
