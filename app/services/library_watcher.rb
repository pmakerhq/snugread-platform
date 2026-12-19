# Watches every library folder and enqueues an incremental scan of the libraries that changed.
# Run by the Puma plugin (lib/puma/plugin/library_watcher.rb). Listen debounces events with
# wait_for_delay, and LibraryScanJob discards duplicate scans, so one scan per batch is enough.
class LibraryWatcher
  REFRESH_INTERVAL = 60
  DEBOUNCE = 5

  def initialize(polling: ENV["SNUGREAD_WATCH_POLLING"] == "true", logger: Rails.logger)
    @polling = polling
    @logger = logger
    @watched = []
  end

  # Blocks, so call it from a dedicated thread. Any listener error stops the watcher: the
  # hourly recurring rescan keeps libraries in sync.
  def run
    loop do
      Rails.application.executor.wrap { refresh }
      sleep REFRESH_INTERVAL
    end
  rescue StandardError => e
    @logger.error("LibraryWatcher stopped, relying on the hourly rescan: #{e.class}: #{e.message}")
  ensure
    stop
  end

  # Restarts the listener when libraries were added or removed.
  def refresh
    paths = Library.order(:path).pluck(:path)
    return if paths == @watched

    stop
    @watched = paths
    return if paths.empty?

    @listener = Listen.to(*paths, wait_for_delay: DEBOUNCE, force_polling: @polling) do |*changes|
      Rails.application.executor.wrap { changed(changes.flatten) }
    end
    @listener.start
    @logger.info("LibraryWatcher watching #{paths.size} #{'library'.pluralize(paths.size)}#{' (polling)' if @polling}")
  end

  def stop
    @listener&.stop
    @listener = nil
    @watched = []
  end

  # One scan per affected library, whatever the number of events.
  def changed(paths)
    Library.where(path: Library.pluck(:path).select { |root| paths.any? { |path| path == root || path.start_with?(File.join(root, "")) } })
           .find_each { |library| LibraryScanJob.perform_later(library) }
  end
end
