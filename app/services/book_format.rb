require "zip"

# Detects the format of a book file by content. The extension is only a pre-filter
# (EXTENSION_FORMATS) and the mobi/azw3 tie-breaker.
module BookFormat
    EXTENSION_FORMATS = { ".epub" => "epub", ".pdf" => "pdf", ".cbz" => "cbz", ".cbr" => "cbr",
                        ".mobi" => "mobi", ".azw" => "mobi", ".azw3" => "azw3" }.freeze
  IMAGE_ENTRY = /\.(jpe?g|png|gif|webp)\z/i

  module_function

  def book_extension?(path) = EXTENSION_FORMATS.key?(File.extname(path.to_s).downcase)

  # Format a file claims by name only, used to record a failed book whose content is unusable.
  def from_extension(path) = EXTENSION_FORMATS[File.extname(path.to_s).downcase]

  # Returns "epub", "pdf", "cbz", "cbr", "mobi", "azw3" or nil.
  def detect(path)
    head = File.binread(path, 68) || ""
    return "pdf" if head.start_with?("%PDF-")
    return "cbr" if head.start_with?("Rar!\x1A\x07".b)
    return zip_format(path) if head.start_with?("PK\x03\x04".b)
    return palmdb_format(path, head) if head.byteslice(60, 8) == "BOOKMOBI"

    nil
  end

  def zip_format(path)
    Zip::File.open(path) do |zip|
      mimetype = zip.find_entry("mimetype")
      return "epub" if mimetype && mimetype.size <= 64 && mimetype.get_input_stream.read.strip == "application/epub+zip"

      "cbz" if zip.each.any? { |entry| entry.file? && entry.name.match?(IMAGE_ENTRY) }
    end
  rescue Zip::Error
    nil
  end

  # ponytail: KF8 boundary sniffing is skipped, the .azw3 extension decides.
  def palmdb_format(path, _head)
    File.extname(path.to_s).casecmp?(".azw3") ? "azw3" : "mobi"
  end
end
