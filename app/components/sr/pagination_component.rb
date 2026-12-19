module Sr
  # Previous / next with "Page X of Y", driven by a pagy object. Keeps the other query params.
  class PaginationComponent < ApplicationComponent
    def initialize(pagy:)
      @pagy = pagy
    end

    def render? = @pagy.last > 1

    def call
      tag.nav(class: "sr-pager", "aria-label": t("browse.pagination.label")) do
        safe_join([ link(@pagy.previous, "chevron-left", t("browse.pagination.previous"), rel: :prev),
                    tag.span(t("browse.pagination.page", page: @pagy.page, pages: @pagy.last), class: "sr-pager__status"),
                    link(@pagy.next, "chevron-right", t("browse.pagination.next"), rel: :next, trailing: true) ])
      end
    end

    private
      def link(page, icon, label, rel:, trailing: false)
        icon_tag = helpers.sr_icon(icon)
        content = trailing ? safe_join([ label, icon_tag ]) : safe_join([ icon_tag, label ])
        if page
          tag.a(content, href: @pagy.page_url(page), rel:, class: "sr-btn sr-btn--secondary")
        else
          tag.span(content, class: "sr-btn sr-btn--secondary", "aria-disabled": true)
        end
      end
  end
end
