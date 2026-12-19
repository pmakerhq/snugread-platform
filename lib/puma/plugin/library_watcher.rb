require "puma/plugin"

# Starts LibraryWatcher next to Puma, in the master process only, so there is exactly one
# watcher per container. Disabled with SNUGREAD_WATCH=false.
Puma::Plugin.create do
  def start(launcher)
    return if ENV["SNUGREAD_WATCH"] == "false"

    launcher.events.after_booted do
      @thread = Thread.new do
        Thread.current.name = "library_watcher"
        require File.expand_path("config/environment", Dir.pwd) unless defined?(Rails) && Rails.application&.initialized?
        LibraryWatcher.new.run
      end
    end
    launcher.events.after_stopped { @thread&.kill }
  end
end
