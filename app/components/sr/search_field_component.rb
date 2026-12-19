module Sr
  # Header search box: a GET form to the results page. Suggestions are not built yet.
  class SearchFieldComponent < ApplicationComponent
    def initialize(url:, value: nil, name: "q")
      @url = url
      @value = value
      @name = name
    end
  end
end
