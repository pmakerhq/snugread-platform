# Readers with a name, at a known place of a real EPUB of three chapters.
module ReadingTogetherHelpers
  CHAPTERS = { "one" => %w[ Alpha Beta Gamma ], "two" => %w[ Delta Epsilon Zeta ], "three" => %w[ Eta Theta Iota ] }.freeze

  def novel(library, **attributes)
    items = CHAPTERS.keys.map { %(<item id="#{_1}" href="#{_1}.xhtml" media-type="application/xhtml+xml"/>) }.join
    build_epub(Pathname(library.path).join("novel.epub"), metadata: "<dc:title>Novel</dc:title>",
               manifest: "#{items}</manifest><spine>#{CHAPTERS.keys.map { %(<itemref idref="#{_1}"/>) }.join}</spine><manifest>",
               entries: CHAPTERS.to_h { |name, words| [ "OEBPS/#{name}.xhtml", %(<html xmlns="http://www.w3.org/1999/xhtml"><head><title>T</title></head><body>#{words.map { "<p>#{_1}</p>" }.join}</body></html>) ] })
    create(:book, library:, relative_path: "novel.epub", format: "epub", status: "ready", title: "Novel", **attributes).tap do |book|
      SearchIndexJob.perform_now(book.id)
      CHAPTERS.keys.each { |name| book.sections.where("href LIKE ?", "%#{name}.xhtml").update_all(title: "Chapter #{name}") }
    end
  end

  def section(book, name) = book.sections.find_by!(href: "OEBPS/#{name}.xhtml")

  # What the web reader saves with the last page of a chapter on screen. The chapter itself is read once the next begins.
  def read_to(user, book, name, share: 1.0)
    row = section(book, name)
    total = row.start_fraction + ((row.end_fraction - row.start_fraction) * share)
    locator = { "href" => row.href, "locations" => { "progression" => 0.0, "totalProgression" => total, "cfi" => "epubcfi(/6/2!/4,/2/1:0,/4/1:3)" } }
    ReadingProgress.save_for!(user:, book:, locator:, percentage: total)
  end

  def note_on(user, book, name, text, note: "A note on #{text}", shared: true)
    row = section(book, name)
    locator = { "href" => row.href, "title" => row.title, "type" => "application/xhtml+xml",
                "locations" => { "cfi" => "epubcfi(/6/2!/4/2,/1:0,/1:3)", "progression" => 0.5, "totalProgression" => (row.start_fraction + row.end_fraction) / 2 } }
    create(:annotation, user:, book:, text:, note:, locator:, shared:)
  end
end

RSpec.configure { |config| config.include ReadingTogetherHelpers }
