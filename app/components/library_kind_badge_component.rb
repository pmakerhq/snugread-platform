class LibraryKindBadgeComponent < ApplicationComponent
  def initialize(library:)
    @library = library
  end

  def call
    if @library.managed?
      tag.span(safe_join([ sr_icon("archive-box"), t("library_kinds.managed") ]), class: "sr-pill sr-pill--info")
    else
      tag.span(safe_join([ sr_icon("folder"), t("library_kinds.external") ]), class: "sr-pill")
    end
  end
end
