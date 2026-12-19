require "open3"
require "timeout"

module Extractors
  # CBR through bsdtar (libarchive: RAR4 and RAR5, no non-free unrar). Arguments are always passed
  # as an array, entry names after "--" and glob-escaped.
  class Cbr < ComicArchive
    TIMEOUT = 60
    MAX_LISTING_BYTES = 5.megabytes
    RAR4_VOLUME = 0x0001
    RAR4_HEADERS_ENCRYPTED = 0x0080
    RAR4_FILE_ENCRYPTED = 0x0004

    # Also checked before serving pages: encrypted data would otherwise be extracted as garbage.
    def pages
      inspect_rar4_header
      super
    end

    private

    def list
      bsdtar("-tf", @path, limit: MAX_LISTING_BYTES).split(/\r?\n/).reject { _1.empty? || _1.end_with?("/") }
                                                    .map { _1.dup.force_encoding(Encoding::UTF_8) }
    end

    def read(name, max)
      bsdtar("-xOf", @path, "--", name.b.gsub(/[\\*?\[\]]/n) { "\\#{_1}" }, limit: max, name:)
    end

    # RAR4 flags libarchive does not report: multi-volume archives and encryption (encrypted file
    # data would otherwise be streamed as garbage). RAR5 encryption is reported by bsdtar itself.
    # ponytail: only the first file header is inspected.
    def inspect_rar4_header
      head = File.binread(@path, 4096, 0).to_s
      return unless head.start_with?("Rar!\x1A\x07\x00".b) && head.bytesize > 20

      flags = head.unpack1("@10v")
      raise UnreadableFile.new(:archive_multivolume) if flags.anybits?(RAR4_VOLUME)
      raise DrmProtected.new(:archive_encrypted) if flags.anybits?(RAR4_HEADERS_ENCRYPTED)

      offset = 7 + head.unpack1("@12v")
      raise DrmProtected.new(:archive_encrypted) if head.getbyte(offset + 2) == 0x74 && head.unpack1("@#{offset + 3}v").anybits?(RAR4_FILE_ENCRYPTED)
    rescue SystemCallError
      raise UnreadableFile.new(:archive_unreadable)
    end

    def bsdtar(*args, limit:, name: nil)
      Open3.popen3("bsdtar", *args) do |stdin, out, err, wait|
        stdin.close
        out.binmode
        errors = Thread.new { err.read.to_s rescue "" }
        data = begin
          Timeout.timeout(TIMEOUT) { out.read(limit + 1) }.to_s
        rescue Timeout::Error
          stop(wait)
          raise UnreadableFile.new(:archive_timeout)
        end
        if data.bytesize > limit
          stop(wait)
          raise name ? TooLarge.new(name.scrub.truncate(80)) : UnreadableFile.new(:archive_too_many_entries, max: MAX_ENTRIES)
        end
        raise_failure(errors.value) unless wait.value.success?

        data
      end
    rescue Errno::ENOENT
      raise UnreadableFile.new(:archive_tool_missing)
    end

    def stop(wait)
      Process.kill("TERM", wait.pid)
    rescue Errno::ESRCH
      nil
    end

    def raise_failure(stderr)
      raise DrmProtected.new(:archive_encrypted) if stderr.match?(/encrypt|passphrase|password/i)

      raise UnreadableFile.new(:archive_unreadable)
    end
  end
end
