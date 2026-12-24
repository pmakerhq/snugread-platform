# Books imported before KOReader sync existed get their digests in the background, once.
class BackfillBookDigests < ActiveRecord::Migration[8.1]
  def up
    BookDigestBackfillJob.perform_later
  end

  def down
  end
end
