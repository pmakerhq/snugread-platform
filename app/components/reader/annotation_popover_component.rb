module Reader
  # Popover shown after a text selection or a click on a highlight: 4 colors, a note and delete.
  # Driven by the reader-annotations controller; nothing is rendered per annotation here.
  class AnnotationPopoverComponent < ApplicationComponent
    COLORS = Annotation.colors.keys.freeze
  end
end
