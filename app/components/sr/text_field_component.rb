module Sr
  class TextFieldComponent < ApplicationComponent
    TYPES = %i[ text email password url number search date ].freeze

    def initialize(form:, attribute:, label: nil, type: :text, multiline: false, rows: 4, help: nil, placeholder: nil,
                   required: false, disabled: false, autocomplete: nil, autofocus: false, mono: false, list: nil)
      @form = form
      @attribute = attribute
      @label = label
      @type = type.to_sym
      @multiline = multiline
      @rows = rows
      @help = help
      @placeholder = placeholder
      @required = required
      @disabled = disabled
      @autocomplete = autocomplete
      @autofocus = autofocus
      @mono = mono
      @list = list
      raise ArgumentError, "unknown type #{type}" unless TYPES.include?(@type)
    end

    def label
      @label || @form.object.class.human_attribute_name(@attribute)
    end

    def error
      @form.object&.errors&.[](@attribute)&.first
    end

    def control_id
      [ @form.options[:namespace], @form.object_name, @attribute ].compact.join("_")
    end

    def described_by
      ids = []
      ids << "#{control_id}_help" if @help
      ids << "#{control_id}_error" if error
      ids.join(" ").presence
    end

    def control_options
      { id: control_id, class: class_names(@multiline ? "sr-textarea" : "sr-input", "font-mono": @mono),
        placeholder: @placeholder, required: @required, disabled: @disabled, autocomplete: @autocomplete,
        autofocus: @autofocus, list: @list, "aria-invalid": (true if error), "aria-describedby": described_by }
    end

    def control
      if @multiline
        @form.text_area @attribute, rows: @rows, **control_options
      else
        @form.public_send(:"#{@type}_field", @attribute, **control_options)
      end
    end
  end
end
