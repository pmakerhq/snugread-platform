module Reader
  # What the dictionaries say about the selected word (Books::DefinitionsController), in a sheet. Only rendered when there
  # is somewhere to look. See docs/design-system/components/DictionarySheet.md.
  class DictionarySheetComponent < ApplicationComponent
    def initialize(book:)
      @book = book
    end
  end
end
