module Annotations
  # Home page: up to three past highlights of the reader, the same all day (HighlightReturn.today). Nothing at all when
  # there is nothing to show. See docs/design-system/components/Passage.md.
  class ReturningComponent < ApplicationComponent
    def initialize(returns:, **html_options)
      @returns = returns.to_a
      @html_options = html_options
    end

    def render? = @returns.any?
  end
end
