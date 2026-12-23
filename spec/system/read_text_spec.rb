require "rails_helper"

# Proves, in the real reader, that the sections stored by SearchIndexJob match the reader's own measure and that
# Books::ReadText stops exactly where the page on screen begins. Also runs on real books, outside CI:
#
#   READER_BOOKS=/path/to/books bundle exec rspec spec/system/read_text_spec.rb
RSpec.describe "Text read so far", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:root) { Pathname(library.path) }
  let!(:user) { create(:user) }

  # Turns every page from the start: the locator the reader announces, and the text of the section above the page.
  let(:walk) do
    <<~JS
      async () => {
        const view = document.querySelector("foliate-view")
        const { renderer, book } = view
        renderer.removeAttribute("animated")
        let locator
        document.addEventListener("reader:relocate", event => { locator = event.detail.locator })
        const pages = []
        const note = index => {
          const { doc } = renderer.getContents()[0]
          const { range } = view.lastLocation
          const above = doc.createRange()
          above.setStart(doc.body, 0)
          if (range) above.setEnd(range.startContainer, range.startOffset)
          pages.push({ index, locator, above: range ? above.toString() : null, atEnd: Boolean(renderer.atEnd) })
        }
        for (let index = 0; index < book.sections.length; index++) {
          if (book.sections[index].linear === "no" && !book.sections[index].load) continue
          await renderer.goTo({ index, anchor: 0 })
          note(index)
          while (renderer.pages && renderer.page < renderer.pages - 2 && pages.length < 20000) {
            await renderer.next()
            note(index)
          }
        }
        return { pages, fractions: view.getSectionFractions(), hrefs: book.sections.map(({ id }, index) => typeof id === "string" ? id : `section/${index}`) }
      }
    JS
  end

  def index_book(path, format)
    create(:book, library:, relative_path: Pathname(path).relative_path_from(root).to_s, format:, status: "ready", title: "Read").tap { SearchIndexJob.perform_now(_1.id) }
  end

  def walk_through(book)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    expect(page).to have_content("Novels")
    visit book_reader_path(book)
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])", wait: 20)
    page.driver.with_playwright_page { |browser_page| browser_page.evaluate(walk) }
  end

  def read_at(book, locator)
    progress = user.reading_progresses.find_or_initialize_by(book:)
    progress.update_columns(locator:, percentage: 0) if progress.persisted?
    progress.update!(locator:, percentage: 0) unless progress.persisted?
    Books::ReadText.new(book: book.reload, user:).sections
  end

  def letters(text) = text.to_s.gsub(/[[:space:]]+/, "")

  def expect_same_measure(book, walked)
    sections = book.sections.to_a
    expect(sections.map(&:href)).to eq(walked["hrefs"])
    expect([ 0.0, *sections.map(&:end_fraction) ]).to match(walked["fractions"].map { be_within(1e-9).of(_1) })
  end

  # Every page: whole sections are all before the one on screen, and the last one stops where the page begins.
  def expect_no_spoiler(book, pages, exact:)
    counts = Hash.new(0)
    pages.each do |page|
      read = read_at(book, page["locator"])
      if page.dig("locator", "locations", "totalProgression") >= 1 - 1e-6
        counts[:end] += 1
        next
      end
      whole, started = read.partition(&:complete)
      expect(whole.map(&:position)).to all(be < page["index"])
      above = letters(page["above"])
      counts[started.any? || above.empty? ? :exact : :left_out] += 1
      expect(letters(started.first.text)).to eq(above) if started.any?
    end
    expect(counts[:left_out]).to eq(0), "section left out on #{counts}" if exact
    counts
  end

  # Accented names, notes outside the reading order, a missing document, tables, dense and sparse pages.
  def tricky_epub
    dense = ->(n, words) { Array.new(n) { |i| "<p id=\"p#{i}\">Paragraph #{i}, <em>caf&eacute;</em>&nbsp;au lait &amp; 🦊<!-- note --> #{"many words of text " * words}</p>" }.join("\n") }
    page_of = ->(body) { %(<?xml version="1.0" encoding="utf-8"?>\n<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.1//EN" "http://www.w3.org/TR/xhtml11/DTD/xhtml11.dtd">\n<html xmlns="http://www.w3.org/1999/xhtml"><head><title>T</title></head><body>#{body}</body></html>) }
    # Short lines first, dense text after: half of the pages is far less than half of the text.
    uneven = "<div><h2>Verse</h2>#{"<p>Oh</p><p><br/></p>" * 60}<blockquote>#{dense.(12, 60)}</blockquote></div>"
    documents = { "nav.xhtml" => page_of.("<nav><ol><li>One</li></ol></nav>"), "one two.xhtml" => page_of.("<h1>One</h1>#{dense.(10, 30)}"),
                  "notes.xhtml" => page_of.(dense.(5, 30)), "été.xhtml" => page_of.(uneven), "end.xhtml" => page_of.("<h1>End</h1><table><tbody>#{"<tr><td>Row</td><td>cell</td></tr>" * 80}</tbody></table>#{dense.(3, 40)}"),
                  "back.xhtml" => page_of.(dense.(5, 10)) }
    manifest = documents.keys.map.with_index { |name, i| %(<item id="d#{i}" href="#{URI::RFC2396_PARSER.escape(name)}" media-type="application/xhtml+xml"#{' properties="nav"' if i.zero?}/>) }.join
    spine = %(</manifest><spine><itemref idref="d0"/><itemref idref="gone"/><itemref idref="d1"/><itemref idref="d2" linear="no"/><itemref idref="d3"/><itemref idref="d4"/><itemref idref="d5" linear="no"/></spine><manifest>)
    allow(Zip).to receive(:unicode_names).and_return(true) # names marked as UTF-8, as the EPUB format asks
    build_epub(root.join("tricky.epub"), metadata: "<dc:title>Tricky</dc:title>", manifest: "#{manifest}#{spine}", entries: documents.transform_keys { "OEBPS/#{_1}" })
  end

  it "stops at the top of the page on screen, on every page of an EPUB with notes and markup of all kinds" do
    book = index_book(tricky_epub, "epub")
    walked = walk_through(book)

    expect_same_measure(book, walked)
    linear = walked["pages"].reject { [ 2, 5 ].include?(_1["index"]) }
    expect(expect_no_spoiler(book, linear, exact: true)[:exact]).to be > 15
    # Notes opened from a link: at the end of the book for the reader, no reading position here.
    (walked["pages"] - linear).each { expect(read_at(book, _1["locator"])).to eq([]) }
  end

  %w[ alice.mobi alice.azw3 both.mobi ].each do |name|
    it "gives the sections before the one on screen in #{name}" do
      FileUtils.cp(file_fixture("conversion/#{name}"), root.join(name))
      book = index_book(root.join(name), File.extname(name).delete("."))
      walked = walk_through(book)

      expect_same_measure(book, walked)
      expect_no_spoiler(book, walked["pages"], exact: false)
    end
  end

  Dir.glob(File.join(ENV.fetch("READER_BOOKS", "/nonexistent"), "*.{epub,mobi,azw3}")).each do |file|
    it "matches the reader on #{File.basename(file)}" do
      FileUtils.cp(file, root.join(File.basename(file)))
      book = index_book(root.join(File.basename(file)), File.extname(file).delete("."))
      walked = walk_through(book)

      expect_same_measure(book, walked)
      pages = walked["pages"]
      sample = pages.each_slice([ pages.size / 150, 1 ].max).map(&:sample)
      counts = expect_no_spoiler(book, sample, exact: false)
      RSpec.configuration.reporter.message "#{File.basename(file)}: #{book.sections.size} sections, #{pages.size} pages, #{sample.size} checked #{counts}"
    end
  end
end
