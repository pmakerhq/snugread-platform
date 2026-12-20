# Before providers cooled down one by one, a single rate-limited provider made every enrichment job
# retry with growing waits while its book stayed on "Looking up…". Their pending jobs now run with
# the new behaviour; this only clears the stale step (idempotent, runs once on boot via db:prepare).
class ReleaseStalledEnrichments < ActiveRecord::Migration[8.1]
  def up
    MetadataEnrichmentJob.release_stalled_books
  end

  def down
  end
end
