require "zip"

module Comics
  # Copies the pages of a CBR into a CBZ, in the order of the web reader. Pages are renamed 0001.jpg, 0002.png...:
  # readers sort entries by plain name, which would put "page10" before "page2" and shift the page numbers that reading
  # positions rely on. Images are stored as they are. RAR decoding and its limits are those of Comics::Archive.
  class CbzWriter
    TIME = Zip::DOSTime.new(2020, 1, 1) # fixed, so that the same pages give the same checksum

    def self.call(book, target)
      # Extracted beside the target, which the caller cleans up: a conversion adds nothing to the web reader's cache.
      archive = Archive.new(book, extract_to: File.dirname(target))
      info = Extractors::ComicArchive.for(book.readable_path).comic_info_xml
      written = 0
      Zip::OutputStream.open(target.to_s) do |zip|
        put(zip, "ComicInfo.xml", info) if info
        archive.pages.each do |page|
          bytes = archive.page(page[:number])
          written += bytes.bytesize
          raise Extractors::UnreadableFile, :archive_too_large if written > Archive::MAX_EXTRACTED_BYTES

          put(zip, format("%04d%s", page[:number], File.extname(page[:name]).downcase), bytes)
        end
      end
    rescue Archive::PageNotFound
      raise Extractors::UnreadableFile, :archive_unreadable
    end

    def self.put(zip, name, bytes)
      zip.put_next_entry(Zip::Entry.new("", name, compression_method: Zip::Entry::STORED, size: bytes.bytesize, time: TIME))
      zip.write(bytes)
    end
    private_class_method :put
  end
end
