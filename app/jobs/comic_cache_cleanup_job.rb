# Keeps the disposable caches small: storage/cache/comics/ (extracted CBR archives) and storage/cache/readable/ (files
# converted for native clients). Drops what was not read for 7 days, then the least recently read entries until each
# cache fits its cap (SNUGREAD_COMIC_CACHE_MAX_MB, SNUGREAD_READABLE_CACHE_MAX_MB).
class ComicCacheCleanupJob < ApplicationJob
  queue_as :maintenance

  MAX_AGE = 7.days

  def perform
    clean(Comics::Archive.cache_root, "SNUGREAD_COMIC_CACHE_MAX_MB")
    clean(ReadableFile.cache_root, "SNUGREAD_READABLE_CACHE_MAX_MB")
  end

  private
    def clean(root, limit)
      return unless root.directory?

      # Reading a page or downloading a file touches its entry, so mtime is the last access.
      entries = root.children.reject { _1.extname == ".lock" }.sort_by(&:mtime)
      stale, kept = entries.partition { _1.mtime < MAX_AGE.ago }
      stale.each { remove(_1) }

      max_bytes = Integer(ENV.fetch(limit, 2048)).megabytes
      total = kept.sum { size(_1) }
      kept.each do |entry|
        break if total <= max_bytes

        total -= size(entry)
        remove(entry)
      end
    end

    def size(entry)
      return entry.size if entry.file?

      Dir.glob("**/*", base: entry.to_s).sum { File.size(entry.join(_1)) rescue 0 }
    end

    def remove(entry)
      FileUtils.rm_rf(entry)
      FileUtils.rm_f("#{entry}.lock")
    end
end
