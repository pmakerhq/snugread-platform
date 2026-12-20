module ApplicationHelper
  include Heroicon::ApplicationHelper

  # Heroicons (outline) rendered with the design system's .sr-icon class.
  def sr_icon(name, small: false, **options)
    heroicon name, variant: :outline, options: { class: class_names("sr-icon", "sr-icon--sm": small), "aria-hidden": true, **options }
  end

  # A file path that wraps after each "/" instead of mid-word. On phones the folders are truncated in the middle
  # and the file name stays whole; the full path is in the title and in the text read by screen readers.
  def sr_path(path)
    path = path.to_s
    folders, _, file = path.rpartition("/")
    folders += "/" if path.include?("/")
    parts = folders.split(%r{(?<=/)}).flat_map { [ it, tag.wbr ] }
    tag.span(class: "sr-path", title: path) do
      safe_join([ (tag.span(safe_join(parts), class: "sr-path__dir") if parts.any?), tag.span(file, class: "sr-path__file") ].compact)
    end
  end
end
