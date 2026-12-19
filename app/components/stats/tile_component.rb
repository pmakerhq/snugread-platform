module Stats
  # One headline figure with its label.
  class TileComponent < ApplicationComponent
    def initialize(label:, value:, icon:)
      @label = label
      @value = value
      @icon = icon
    end

    def call
      tag.div(class: "sr-stat") do
        safe_join([
          tag.dt(safe_join([ sr_icon(@icon), @label ]), class: "sr-stat__label"),
          tag.dd(@value, class: "sr-stat__value")
        ])
      end
    end
  end
end
