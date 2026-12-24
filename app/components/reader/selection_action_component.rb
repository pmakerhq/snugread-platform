module Reader
  # One action of the selection popover: icon over a short label. The feature behind it brings its own
  # Stimulus controller, which hears `reader:selection` (docs/design-system/components/ReaderTools.md).
  class SelectionActionComponent < ApplicationComponent
    def initialize(icon:, label:, **html_options)
      @icon = icon
      @label = label
      @html_options = html_options
    end

    def call
      tag.button(type: :button, class: "sr-hl-action", **@html_options) { safe_join([ sr_icon(@icon), tag.span(@label) ]) }
    end
  end
end
