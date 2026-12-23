json.user_id Current.user.id
json.csrf_token form_authenticity_token
json.server_time Time.current.iso8601(3)
json.stamp KeptBooks.page_stamp(Current.user)
json.books @copies do |copy|
  json.id copy.id
  json.format copy.format
  json.title copy.title
  json.author copy.book.authors.first&.name
  json.version copy.version
  json.size copy.size
  json.stamp copy.stamp
  if (volume = copy.next_volume)
    json.next do
      json.extract! volume, :id, :format
      json.title KeptBooks.title_of(volume)
      json.author volume.authors.first&.name
    end
  end
  json.cover url_for(copy.book.cover.variant(:medium)) if copy.book.cover.attached?
  if copy.progress
    json.progress do
      json.extract! copy.progress, :locator, :device_name
      json.percentage copy.progress.percentage.to_f
      json.read_at copy.progress.read_at.iso8601(3)
    end
  end
end
# Files PDF.js asks for while it draws, unlike the assets named in the page.
if @copies.any? { _1.format == "pdf" }
  root = Rails.public_path.join("pdfjs")
  json.pdf_files root.glob("*/*").map { "/pdfjs/#{_1.relative_path_from(root)}" }
end
