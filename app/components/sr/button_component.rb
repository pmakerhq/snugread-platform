module Sr
  class ButtonComponent < ApplicationComponent
    VARIANTS = %i[ primary secondary quiet ghost danger ].freeze

    def initialize(variant: :primary, type: :button, href: nil, icon: nil, block: false, disabled: false, busy: false, **html_options)
      @variant = variant.to_sym
      @type = type
      @href = href
      @icon = icon
      @block = block
      @disabled = disabled
      @busy = busy
      @html_options = html_options
      raise ArgumentError, "unknown variant #{variant}" unless VARIANTS.include?(@variant)
    end

    def call
      if @href
        tag.a(content_with_icon, href: (@href unless @disabled), **options, "aria-disabled": (true if @disabled))
      else
        tag.button(content_with_icon, type: @type, **options, disabled: @disabled || @busy, "aria-busy": (true if @busy))
      end
    end

    private
      def options
        @html_options.merge(class: class_names("sr-btn", { "sr-btn--#{@variant}" => @variant != :primary, "sr-btn--block" => @block }, @html_options[:class]))
      end

      def content_with_icon
        safe_join([ (sr_icon("arrow-path", class: "sr-icon sr-btn__spinner") if @busy && !@href), (sr_icon(@icon) if @icon), content ])
      end
  end
end
