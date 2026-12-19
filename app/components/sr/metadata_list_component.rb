module Sr
  # Definition list of book facts; entries with a blank value are left out.
  class MetadataListComponent < ApplicationComponent
    # items: [[label, value], [label, value, :mono]]
    def initialize(items:)
      @items = items.reject { |_, value, _| value.blank? }
    end

    def render? = @items.any?

    def call
      tag.dl(class: "sr-meta") do
        safe_join(@items.map { |label, value, mono|
          tag.div(tag.dt(label) + tag.dd(value, class: ("sr-meta__mono" if mono)), class: "sr-meta__item")
        })
      end
    end
  end
end
