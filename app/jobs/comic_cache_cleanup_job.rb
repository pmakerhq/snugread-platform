# Keeps storage/cache/comics/ (extracted CBR archives, disposable) small: drops directories not
# read for 7 days, then the least recently read ones until the cache fits SNUGREAD_COMIC_CACHE_MAX_MB.
class ComicCacheCleanupJob < ApplicationJob
  queue_as :maintenance

  MAX_AGE = 7.days

  def perform
    root = Comics::Archive.cache_root
    return unless root.directory?

    # Reading a page touches its directory, so mtime is the last access.
    dirs = root.children.select(&:directory?).sort_by(&:mtime)
    stale, kept = dirs.partition { _1.mtime < MAX_AGE.ago }
    stale.each { remove(_1) }

    total = kept.sum { size(_1) }
    kept.each do |dir|
      break if total <= max_bytes

      total -= size(dir)
      remove(dir)
    end
  end

  private
    def max_bytes = Integer(ENV.fetch("SNUGREAD_COMIC_CACHE_MAX_MB", 2048)).megabytes

    def size(dir) = Dir.glob("**/*", base: dir.to_s).sum { File.size(dir.join(_1)) rescue 0 }

    def remove(dir)
      FileUtils.rm_rf(dir)
      FileUtils.rm_f("#{dir}.lock")
    end
end
