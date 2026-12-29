# Small servers (SNUGREAD_LOW_MEMORY): libvips keeps no finished operation and works on one thread per image.
# The rest of this mode is in config/puma.rb, config/queue.yml, config/database.yml and bin/docker-entrypoint.
if ENV["SNUGREAD_LOW_MEMORY"] == "true"
  Rails.application.config.after_initialize do
    require "vips"
    Vips.cache_set_max(0)
    Vips.concurrency_set(1)
  end
end
