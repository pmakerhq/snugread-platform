module Enrichment
  # Downloads a cover and keeps it only when it is a real image: at most 5 MB, sniffed content
  # type among jpeg/png/webp/gif, at least 100x100 (placeholders are 1x1).
  module Cover
    MAX_BYTES = 5.megabytes
    EXTENSIONS = { "image/jpeg" => "jpg", "image/png" => "png", "image/webp" => "webp", "image/gif" => "gif" }.freeze
    MIN_SIDE = 100

    module_function

    # { io:, filename:, content_type: } or nil.
    def fetch(url, provider:)
      return if url.blank?

      data = Http.binary(url, provider:, max_bytes: MAX_BYTES)
      return if data.blank?

      type = Marcel::MimeType.for(StringIO.new(data))
      return unless EXTENSIONS.key?(type)
      return unless large_enough?(data)

      { io: StringIO.new(data), filename: "cover.#{EXTENSIONS.fetch(type)}", content_type: type }
    rescue BlockedHost
      nil
    end

    def large_enough?(data)
      image = Vips::Image.new_from_buffer(data, "")
      image.width >= MIN_SIDE && image.height >= MIN_SIDE
    rescue Vips::Error
      false
    end
  end
end
