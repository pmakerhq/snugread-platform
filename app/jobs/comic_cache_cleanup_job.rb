# Keeps the disposable caches small: storage/cache/comics/ (extracted CBR archives) and storage/cache/readable/ (files
# converted for native clients). Drops what was not read for 7 days, then the least recently read entries until each
# cache fits its cap (SNUGREAD_COMIC_CACHE_MAX_MB, SNUGREAD_READABLE_CACHE_MAX_MB).
class ComicCacheCleanupJob < ApplicationJob
  queue_as :maintenance

  MAX_AGE = 7.days

  def perform
    clean(Comics::Archive.cache_root, "SNUGREAD_COMIC_CACHE_MAX_MB")
    clean_readable
  end

  # Also called after each conversion, for the file it just wrote (keep): many can be asked for between two daily runs.
  def clean_readable(keep: nil)
    clean(ReadableFile.cache_root, "SNUGREAD_READABLE_CACHE_MAX_MB", keep:)
  end

  private
    def clean(root, limit, keep: nil)
      return unless root.directory?

      # Reading a page or downloading a file touches its entry, so mtime is the last access.
      entries = root.children.reject { _1.extname == ".lock" }.to_h { [ _1, accessed_at(_1) ] }.compact.sort_by(&:last)
      stale, recent = entries.partition { |_, time| time < MAX_AGE.ago }
      stale.each { |entry, _| remove(entry) }

      # The work of a running job only leaves once stale (a killed worker).
      kept = recent.map(&:first).reject { _1.basename.to_s.match?(/(\A|\.)tmp-/) }
      max_bytes = Integer(ENV.fetch(limit, 2048)).megabytes
      total = kept.sum { size(_1) }
      (kept - [ keep ]).each do |entry|
        break if total <= max_bytes

        total -= size(entry)
        remove(entry)
      end
    end

    # Nil for an entry that a job running at the same time just moved or removed.
    def accessed_at(entry)
      entry.mtime
    rescue Errno::ENOENT
      nil
    end

    def size(entry)
      return File.size?(entry).to_i unless entry.directory?

      Dir.glob("**/*", base: entry.to_s).sum { File.size(entry.join(_1)) rescue 0 }
    end

    def remove(entry)
      FileUtils.rm_rf(entry)
      FileUtils.rm_f("#{entry}.lock")
    end
end
