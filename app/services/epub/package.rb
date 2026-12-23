require "zip"

module Epub
  # An EPUB archive opened for reading, with in-memory replacements written out as a new archive.
  # The archive is treated as hostile: entry names escaping the archive are refused and text
  # entries are read with a size cap.
  #
  # Rezip rules (shared with the metadata write-back): `mimetype` first and stored uncompressed,
  # every other entry copied byte-for-byte unless replaced, in the original order.
  class Package
    MAX_TEXT_BYTES = 50.megabytes
    MIMETYPE = "mimetype".freeze

    class Error < StandardError; end
    class TooLarge < Error; end

    # Yields the package; the archive is closed afterwards.
    def self.open(path)
      Zip::File.open(path.to_s) { |zip| yield new(zip) }
    rescue Zip::Error, EOFError, Zlib::Error => e
      raise Error, "not a readable EPUB archive: #{e.message}"
    end

    def initialize(zip)
      @zip = zip
      @replacements = {}
      @additions = {}
      zip.each { |entry| raise Error, "unsafe entry name: #{entry.name.truncate(80)}" if unsafe?(entry.name) }
    end

    def names = @zip.entries.select(&:file?).map(&:name)
    def include?(name) = @additions.key?(name) || @zip.find_entry(name)&.file? || false

    # Uncompressed size of an entry of the archive, 0 when absent.
    def size(name) = @zip.find_entry(name)&.size.to_i

    # Bytes of an entry (binary), as replaced if it was.
    def read(name, max: MAX_TEXT_BYTES)
      return @replacements[name] if @replacements.key?(name)
      return @additions[name] if @additions.key?(name)

      entry = @zip.find_entry(name)
      raise Error, "no such entry: #{name}" unless entry&.file?

      data = entry.get_input_stream { |io| io.read(max + 1) } || ""
      raise TooLarge, name.truncate(80) if data.bytesize > max

      data.b
    end

    def replace(name, bytes)
      raise Error, "no such entry: #{name}" unless include?(name)

      @replacements[name] = bytes.to_s.b
    end

    # A new entry, appended after the existing ones.
    def add(name, bytes)
      raise Error, "unsafe entry name: #{name.truncate(80)}" if unsafe?(name)
      raise Error, "entry exists: #{name}" if include?(name)

      @additions[name] = bytes.to_s.b
    end

    def changed? = @replacements.any? || @additions.any?

    # Writes the archive to `path` (never the archive being read).
    # No Zip64 fields: rubyzip adds them whatever the size, and CREngine (KOReader) refuses such an EPUB.
    def write(path)
      raise Error, "refusing to overwrite the source archive" if File.exist?(path) && File.identical?(path, @zip.name)

      Zip::OutputStream.open(path.to_s, suppress_extra_fields: :zip64) do |out|
        ordered_entries.each { |entry| copy(entry, out) }
        @additions.each do |name, bytes|
          out.put_next_entry(name)
          out.write(bytes)
        end
      end
    end

    private

    def ordered_entries
      entries = @zip.entries
      first = entries.find { _1.name == MIMETYPE }
      first ? [ first, *entries.reject { _1.equal?(first) } ] : entries
    end

    def copy(entry, out)
      method = entry.name == MIMETYPE ? Zip::Entry::STORED : entry.compression_method
      out.put_next_entry(entry.name, nil, nil, method)
      return if entry.directory?

      if @replacements.key?(entry.name)
        out.write(@replacements[entry.name])
      else
        entry.get_input_stream { |io| IO.copy_stream(io, out) }
      end
    end

    def unsafe?(name) = name.start_with?("/") || name.split(%r{[/\\]}).include?("..")
  end
end
