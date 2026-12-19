module ApplicationHelper
  include Heroicon::ApplicationHelper

  # Heroicons (outline) rendered with the design system's .sr-icon class.
  def sr_icon(name, small: false, **options)
    heroicon name, variant: :outline, options: { class: class_names("sr-icon", "sr-icon--sm": small), "aria-hidden": true, **options }
  end
end
