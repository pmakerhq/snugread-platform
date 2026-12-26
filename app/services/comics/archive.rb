require "find"
require "fileutils"
require "open3"
require "zip"

module Comics
  # Pages of a CBZ / CBR book for the web reader. The page list comes from Extractors::ComicArchive
  # (natural order, images only) and is cached per checksum. CBZ entries are read in memory by name;
  # CBR is extracted once into storage/cache/comics/<checksum>/ because per-page reads from a solid
  # RAR are O(n). The archive is hostile: entries are never written outside the cache directory.
  class Archive
    EXTRACT_TIMEOUT = 300
    MAX_EXTRACTED_BYTES = 4.gigabytes
    HEADER_BYTES = 64.kilobytes # enough for the size of nearly every image; the others are read whole

    class PageNotFound < StandardError; end

    def self.cache_root = Rails.root.join("storage/cache/comics")

    # Whether the file itself says it reads from right to left. False when it cannot be opened.
    def self.right_to_left?(book)
      path = book.readable_path or return false

      Rails.cache.fetch("comics/right_to_left/#{book.checksum}") { Extractors::ComicArchive.for(path).right_to_left? }
    rescue Extractors::UnreadableFile, SystemCallError
      false
    end

    # extract_to: where to extract a CBR that the web reader has not already extracted.
    def initialize(book, extract_to: self.class.cache_root)
      @book = book
      @extract_to = Pathname(extract_to)
      @path = book.readable_path or raise PageNotFound
    end

    def count = names.size

    # [{ number:, name:, width:, height: }], cached under the book checksum.
    def pages
      @pages ||= Rails.cache.fetch("comics/pages/v2/#{@book.id}/#{@book.checksum}") do
        names.zip(dimensions).each_with_index.map do |(name, (width, height)), index|
          { number: index + 1, name: name.scrub, width:, height: }
        end
      end
    end

    # Bytes of one page (1-based). Raises PageNotFound out of range, Extractors::UnreadableFile on a bad archive.
    def page(number)
      index = Integer(number.to_s, 10) - 1
      raise PageNotFound unless index.between?(0, count - 1)

      read(index)
    rescue ArgumentError, TypeError
      raise PageNotFound
    end

    private

    def rar? = @rar ||= BookFormat.detect(@path) == "cbr"

    # Entry list cached per checksum (a CBR listing spawns bsdtar), so a page request never re-lists the archive.
    # Failures raise out of the block and are never cached.
    def names
      @names ||= Rails.cache.fetch("comics/names/#{@book.checksum}") do
        Extractors::ComicArchive.pages(@path).tap { raise Extractors::UnreadableFile, :archive_no_images if _1.empty? }
      end
    end

    def read(index)
      rar? ? read_extracted(index) : read_zip(index)
    end

    # [width, height] of every page as a browser shows it, nil when unreadable. The reader needs them before any image
    # loads (pairs of pages, a scroll that does not jump), so only the header of each image is read, in one pass.
    def dimensions
      if rar?
        root = extraction_dir
        return names.map { |name| size_of { |max| File.binread(page_file(root, name), max) } }
      end

      Zip::File.open(@path) do |zip|
        names.map { |name| size_of { |max| zip.find_entry(name.b)&.get_input_stream&.read(max) } }
      end
    rescue Zip::Error
      []
    end

    def size_of
      [ HEADER_BYTES, Extractors::ComicArchive::MAX_ENTRY_BYTES ].each do |max|
        image = Vips::Image.new_from_buffer(yield(max).to_s.b, "")
        turned = image.get_typeof("orientation").nonzero? && image.get("orientation") > 4
        return turned ? [ image.height, image.width ] : [ image.width, image.height ]
      rescue Vips::Error
        next
      end
      nil
    rescue Zip::Error, Zlib::Error, PageNotFound, Extractors::UnreadableFile
      nil
    end

    # -- CBZ ----------------------------------------------------------------------------------

    def read_zip(index)
      Zip::File.open(@path) do |zip|
        entry = zip.find_entry(names[index].b)
        raise PageNotFound unless entry&.file?
        raise Extractors::DrmProtected, :archive_encrypted if entry.gp_flags.anybits?(1)
        raise Extractors::UnreadableFile.new(:entry_too_large, name: names[index].scrub.truncate(80)) if entry.size > Extractors::ComicArchive::MAX_ENTRY_BYTES

        entry.get_input_stream.read(Extractors::ComicArchive::MAX_ENTRY_BYTES + 1).to_s.b
      end
    rescue Zip::Error
      raise Extractors::UnreadableFile, :archive_unreadable
    end

    # -- CBR ----------------------------------------------------------------------------------

    def read_extracted(index)
      root = extraction_dir
      file = page_file(root, names[index])
      raise Extractors::UnreadableFile.new(:entry_too_large, name: names[index].scrub.truncate(80)) if File.size(file) > Extractors::ComicArchive::MAX_ENTRY_BYTES

      FileUtils.touch(root) # last access, used by ComicCacheCleanupJob
      File.binread(file)
    end

    # Path of an extracted page, never outside the extraction directory.
    def page_file(root, name)
      file = File.realpath(File.join(root, name))
      raise PageNotFound unless file.start_with?("#{File.realpath(root)}/") && File.file?(file) && !File.symlink?(file)

      file
    rescue Errno::ENOENT
      raise PageNotFound
    end

    # Extracts once; parallel requests wait on the per-book lock, then find the finished directory.
    def extraction_dir
      shared = self.class.cache_root.join(@book.checksum)
      return shared.to_s if shared.directory?

      target = @extract_to.join(@book.checksum)
      return target.to_s if target.directory?

      FileUtils.mkdir_p(@extract_to)
      File.open(@extract_to.join("#{@book.checksum}.lock"), File::RDWR | File::CREAT, 0o600) do |lock|
        lock.flock(File::LOCK_EX)
        extract(target) unless target.directory?
      end
      target.to_s
    end

    def extract(target)
      tmp = @extract_to.join("#{@book.checksum}.tmp-#{Process.pid}")
      FileUtils.rm_rf(tmp)
      FileUtils.mkdir_p(tmp)
      run_bsdtar(tmp)
      # Only regular files and directories stay, with sane permissions (RAR attributes can leave 000).
      Find.find(tmp.to_s) do |path|
        if File.symlink?(path) || !(File.file?(path) || File.directory?(path))
          FileUtils.rm_rf(path)
          Find.prune
        else
          File.chmod(File.directory?(path) ? 0o755 : 0o644, path)
        end
      end
      File.rename(tmp, target)
    rescue StandardError => e
      Rails.logger.error("Comic extraction failed for book #{@book.id}: #{e.class}: #{e.message}")
      raise
    ensure
      FileUtils.rm_rf(tmp) if tmp
    end

    # rlimit_fsize: no extracted file may grow past MAX_ENTRY_BYTES (bsdtar dies with SIGXFSZ), so a
    # RAR bomb cannot fill the disk one entry at a time.
    def run_bsdtar(dir)
      Open3.popen3("bsdtar", "-xf", @path, "-C", dir.to_s, "--no-same-owner", "--no-same-permissions",
                   rlimit_fsize: Extractors::ComicArchive::MAX_ENTRY_BYTES + 1) do |stdin, out, err, wait|
        stdin.close
        out.close
        errors = Thread.new { err.read.to_s }
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + EXTRACT_TIMEOUT
        until wait.join(1)
          error = :archive_timeout if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
          error ||= :archive_too_large if Dir.glob("**/*", base: dir.to_s).sum { File.size?(File.join(dir, _1)).to_i } > MAX_EXTRACTED_BYTES
          next unless error

          Process.kill("KILL", wait.pid)
          raise Extractors::UnreadableFile, error
        end
        return if wait.value.success?

        raise Extractors::DrmProtected, :archive_encrypted if errors.value.match?(/encrypt|passphrase|password/i)

        raise Extractors::UnreadableFile, :archive_unreadable
      end
    rescue Errno::ENOENT
      raise Extractors::UnreadableFile, :archive_tool_missing
    end
  end
end
