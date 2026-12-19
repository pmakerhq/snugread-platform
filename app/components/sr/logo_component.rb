module Sr
  # The SnugRead logo, inlined from design/brand/*.svg so it follows the active
  # theme: the mark takes the accent role, the wordmark the ink role.
  class LogoComponent < ApplicationComponent
    SOURCES = { mark: "mark", lockup: "lockup" }.freeze

    # variant: :mark (symbol only) or :lockup (symbol + outlined wordmark).
    # decorative: true when the logo sits next to the app name as text.
    def initialize(variant: :lockup, decorative: false, class: nil)
      @variant = variant.to_sym
      @decorative = decorative
      @class = binding.local_variable_get(:class)
    end

    def call
      svg = Rails.root.join("design/brand/#{SOURCES.fetch(@variant)}.svg").read
      svg = svg.sub(/fill="#C2331A"/, 'fill="var(--accent)"').sub(/fill="#241C17"/, 'fill="var(--ink)"')
      attrs = +%( class="sr-logo #{@class}" focusable="false")
      attrs << (@decorative ? ' aria-hidden="true"' : %( role="img" aria-label="#{ERB::Util.h(helpers.t("app_name"))}"))
      svg.sub("<svg ", "<svg#{attrs} ").html_safe # rubocop:disable Rails/OutputSafety -- static file from the repository
    end
  end
end
