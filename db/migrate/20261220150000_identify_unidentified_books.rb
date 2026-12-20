# Books are now identified from their own pages (printed ISBN, barcode, OCR) and cover before the online
# lookups. Books imported before, still without ISBN and named after their file, are looked up once more
# (runs once on boot via db:prepare; the lookup itself is idempotent).
class IdentifyUnidentifiedBooks < ActiveRecord::Migration[8.1]
  def up
    MetadataEnrichmentJob.identify_unidentified_books
  end

  def down
  end
end
