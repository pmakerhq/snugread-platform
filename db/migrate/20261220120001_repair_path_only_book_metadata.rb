# Books imported before comic file names were understood kept the whole file name as title, no
# series and no author, and image-only PDFs got the PDF creation date as publication date. This
# clears those dates and re-analyzes the affected books: path metadata is parsed again, enrichment
# runs, and the files of writable libraries are organized from the result.
class RepairPathOnlyBookMetadata < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      execute <<~SQL
        UPDATE books SET published_on = NULL, metadata_sources = json_remove(metadata_sources, '$.published_on')
        WHERE format = 'pdf' AND json_extract(metadata_sources, '$.published_on') = 'file'
      SQL
    end
    BookAnalysisJob.reanalyze_path_only_books
  end

  def down
  end
end
