# MOBI and AZW3 headers were read 16 bytes too far: existing books have a garbage title, no author and no
# cover. They are analyzed again in the background (runs once on boot via db:prepare).
class ReanalyzeMobiBooks < ActiveRecord::Migration[8.1]
  def up
    BookAnalysisJob.reanalyze_mobi_books
  end

  def down
  end
end
