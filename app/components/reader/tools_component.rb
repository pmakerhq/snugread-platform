module Reader
  # The Tools button of the reader toolbar and its sheet: one row per tool the open book supports.
  # How to add a tool: docs/design-system/components/ReaderTools.md.
  class ToolsComponent < ApplicationComponent
    renders_many :tools, "Tool"

    # One row. `panel:` is the id of the dialog it opens; without one, `data: { action: }` says what it does
    # once the sheet is closed. `toolbar: true` adds a toolbar button from 1024px. The block is the tool's
    # state, shown at the end of the row ("12 min left"). `hidden: true` for a tool its controller shows when it can work.
    class Tool < ApplicationComponent
      attr_reader :icon, :label, :hidden

      def initialize(icon:, label:, panel: nil, toolbar: false, hidden: false, data: {})
        raise ArgumentError, "a tool needs a panel or an action" unless panel || data[:action]

        @icon = icon
        @label = label
        @panel = panel
        @toolbar = toolbar
        @hidden = hidden
        @data = data
      end

      def toolbar? = @toolbar

      # A tool opens its panel or runs its own action, never next to the sheet.
      def data
        return @data.merge(action: "reader-tools#close #{@data[:action]}") unless @panel

        @data.merge(action: [ "reader-tools#open", @data[:action] ].compact.join(" "), reader_tools_panel_param: @panel)
      end

      def aria = @panel ? { haspopup: "dialog" } : {}

      def call
        tag.button(type: :button, class: "sr-menu__item", data:, aria:, hidden:) do
          safe_join([ sr_icon(icon), tag.span(label), (tag.span(content, class: "ml-auto text-body-sm text-ink-muted") if content?) ])
        end
      end
    end
  end
end
