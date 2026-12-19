module Sr
  # Round 44px button showing only an icon; the name lives in aria-label.
  class IconButtonComponent < ApplicationComponent
    def initialize(icon:, label:, variant: :default, pressed: nil, href: nil, disabled: false, **html_options)
      @icon = icon
      @label = label
      @variant = variant.to_sym
      @pressed = pressed
      @href = href
      @disabled = disabled
      @html_options = html_options
      raise ArgumentError, "unknown variant #{variant}" unless %i[ default filled ].include?(@variant)
    end

    def call
      options = @html_options.merge(class: class_names("sr-icon-btn", { "sr-icon-btn--filled" => @variant == :filled }, @html_options[:class]), "aria-label": @label)
      if @href
        tag.a(sr_icon(@icon), href: @href, **options)
      else
        tag.button(sr_icon(@icon), type: :button, disabled: @disabled, "aria-pressed": (@pressed.to_s unless @pressed.nil?), **options)
      end
    end
  end
end
