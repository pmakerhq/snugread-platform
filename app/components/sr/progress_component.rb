module Sr
  # Bar with its value written next to it.
  class ProgressComponent < ApplicationComponent
    def initialize(value:, label:, max: 100, value_text: nil, size: :default)
      @value = value
      @max = max
      @label = label
      @value_text = value_text
      @size = size
    end

    def percent
      @max.zero? ? 0 : (@value * 100.0 / @max).round
    end

    def call
      tag.div(class: class_names("sr-progress", "sr-progress--thin": @size == :thin), role: "progressbar", "aria-label": @label,
              "aria-valuenow": @value, "aria-valuemin": 0, "aria-valuemax": @max, "aria-valuetext": @value_text) do
        safe_join([
          tag.div(tag.div("", class: "sr-progress__fill", style: "width: #{percent}%"), class: "sr-progress__track"),
          tag.span(@value_text || "#{percent}%", class: "sr-progress__value")
        ])
      end
    end
  end
end
