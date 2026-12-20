# Two import defects fixed at the source, applied to existing books without any user action:
# - PDFs with a broken cross-reference table failed import before the Poppler fallback;
# - tool names and placeholders were stored as authors or titles ("CBZ and CBR to PDF Converter").
# The affected books are analyzed again (path metadata, enrichment, then organizing).
class ReanalyzeMalformedPdfs < ActiveRecord::Migration[8.1]
  def up
    BookAnalysisJob.reanalyze_malformed_pdfs
    BookAnalysisJob.drop_junk_file_metadata
  end

  def down
  end
end
