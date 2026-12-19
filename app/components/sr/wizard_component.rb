module Sr
  # Layout of one wizard step: step indicator, the step itself, then back, skip and next actions.
  # The next button submits the step form (by id) so it can sit outside of it with the other actions.
  class WizardComponent < ApplicationComponent
    def initialize(steps:, current:, scope:, form:, next_label: nil, back_path: nil, skip_path: nil)
      @steps = steps.map(&:to_s)
      @current = current.to_s
      @scope = scope
      @form = form
      @next_label = next_label
      @back_path = back_path
      @skip_path = skip_path
    end

    def position
      @steps.index(@current)
    end

    def state(index)
      return :current if index == position

      index < position ? :done : :upcoming
    end

    def name(step)
      helpers.t("#{@scope}.step_names.#{step}")
    end

    def next_label
      @next_label || helpers.t("sr.wizard.next")
    end
  end
end
