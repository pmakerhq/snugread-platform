require "zip"

module Extractors
  class Cbz < ComicArchive
    private

    def list
      Zip::File.open(@path) do |zip|
        raise UnreadableFile.new(:archive_too_many_entries, max: MAX_ENTRIES) if zip.size > MAX_ENTRIES

        files = zip.entries.select(&:file?)
        # Declared sizes are checked here; read() still caps the real bytes.
        oversized = files.find { _1.size > MAX_ENTRY_BYTES }
        raise TooLarge, oversized.name.scrub.truncate(80) if oversized

        files.map { _1.name.dup.force_encoding(Encoding::UTF_8) }
      end
    rescue Zip::Error, EOFError, Zlib::Error
      raise UnreadableFile.new(:archive_unreadable)
    end

    def read(name, max)
      Zip::File.open(@path) do |zip|
        entry = zip.find_entry(name.b) or raise UnreadableFile.new(:archive_unreadable)
        raise DrmProtected.new(:archive_encrypted) if entry.gp_flags.anybits?(1)

        data = entry.get_input_stream { |io| io.read(max + 1) } || ""
        raise TooLarge, name.scrub.truncate(80) if data.bytesize > max

        data.b
      end
    rescue Zip::Error, EOFError, Zlib::Error
      raise UnreadableFile.new(:archive_unreadable)
    end
  end
end
