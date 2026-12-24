module Reader
  # Popover shown after a text selection or a click on a highlight: 4 colors and delete, then a row of actions,
  # the note first. The block adds the others, one Reader::SelectionActionComponent each.
  # Driven by the reader-annotations controller; nothing is rendered per annotation here.
  class AnnotationPopoverComponent < ApplicationComponent
    COLORS = Annotation.colors.keys.freeze
  end
end
