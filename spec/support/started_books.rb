# Books made of given chapters, indexed, and read up to a paragraph the way the web reader records it.
module StartedBooks
  # The beginning of a public domain novel (Jane Austen, 1813), shortened, whose last chapter tells the end.
  NOVEL = {
    "Chapter 1" => [
      "“My dear Mr. Bennet,” said his lady to him one day, “have you heard that Netherfield Park is let at last?”",
      "Mr. Bennet replied that he had not. “But it is,” returned Mrs. Bennet; “for Mrs. Long has just been here.”",
      "“Lizzy has something more of quickness than her sisters,” said Mr. Bennet, and Mrs. Bennet sighed."
    ],
    "Chapter 2" => [
      "Mr. Darcy danced only once with Mrs. Hurst. Everybody hoped that he would never come there again.",
      "Elizabeth Bennet had been obliged, by the scarcity of gentlemen, to sit down for two dances.",
      "Mr. Darcy looked for a moment at Elizabeth, and Elizabeth remained with no very cordial feelings towards him."
    ],
    "Chapter 3" => [
      "Lydia eloped with Mr. Wickham, and Mr. Darcy found them in London.",
      "Elizabeth married Mr. Darcy, and Mrs. Bennet was delighted for Lydia and Mr. Wickham too."
    ]
  }.freeze
  # Chapters long enough to be summed up, which begin with nothing much.
  LONG_NOVEL = NOVEL.transform_values { |paragraphs| [ ("They walked by the river and talked of the weather. " * 40).strip, *paragraphs ] }.freeze
  # What nobody may see, store or send before the last chapter.
  SPOILERS = /Lydia|Wickham|elope|London|married/

  def started_book(chapters = NOVEL, title: "Pride and Prejudice", library: Library.first || create(:library), **attributes)
    name = "#{title.parameterize}.epub"
    path = Pathname(library.path).join(name)
    write_chapters(path, chapters, title)
    create(:book, library:, relative_path: name, format: "epub", status: "ready", title:, language: "en", **attributes).tap { SearchIndexJob.perform_now(_1.id) }
  end

  def write_chapters(path, chapters, title)
    names = chapters.keys.each_index.map { "c#{_1}.xhtml" }
    items = names.map.with_index { |name, i| %(<item id="c#{i}" href="#{name}" media-type="application/xhtml+xml"/>) }.join
    spine = names.each_index.map { %(<itemref idref="c#{_1}"/>) }.join
    nav = chapters.keys.zip(names).map { |label, name| %(<li><a href="#{name}">#{label}</a></li>) }.join
    entries = chapters.values.zip(names).to_h do |paragraphs, name|
      [ "OEBPS/#{name}", xhtml(paragraphs.map { "<p>#{ERB::Util.html_escape(_1)}</p>" }.join) ]
    end
    build_epub(path, metadata: "<dc:title>#{title}</dc:title><dc:language>en</dc:language>",
                     manifest: %(#{items}<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/></manifest><spine>#{spine}</spine><manifest>),
                     entries: entries.merge("OEBPS/nav.xhtml" => xhtml(%(<nav xmlns:epub="http://www.idpf.org/2007/ops" epub:type="toc"><ol>#{nav}</ol></nav>))))
  end

  # The page on screen begins with this paragraph (from 0) of this chapter (from 0).
  def read_until(user, book, chapter, paragraph = 0)
    row = book.sections.find_by!(position: chapter)
    cfi = "epubcfi(/6/#{(chapter + 1) * 2}!/4/#{(paragraph + 1) * 2},/1:0,/1:3)"
    total = row.start_fraction + ((row.end_fraction - row.start_fraction) * (paragraph + 1) / 100.0)
    ReadingProgress.find_or_initialize_by(user:, book:).update!(percentage: total,
      locator: { "href" => row.href, "locations" => { "progression" => paragraph / 100.0, "totalProgression" => total, "cfi" => cfi } })
  end

  def finish(user, book)
    last = book.sections.order(:position).last
    ReadingProgress.find_or_initialize_by(user:, book:).update!(percentage: 1.0, locator: { "href" => last.href, "locations" => { "progression" => 1.0, "totalProgression" => 1.0 } })
    ReadStatus.find_or_initialize_by(user:, book:).update!(status: :read, source: :automatic)
  end

  # The assistant switched on with a stubbed local model.
  def use_reading_assistant(answer = nil)
    use_ai_backend(:ollama, enabled: false)
    Setting.instance.update!(reading_assistant: true)
    stub_ollama(answer || { "chapter" => "They walk by the river.", "story" => "Mr. Bennet and his lady talk." })
  end

  # Everything sent to the model so far, as one string.
  def sent_to_model
    WebMock::RequestRegistry.instance.requested_signatures.hash.keys.map { |request| JSON.parse(request.body)["messages"].map { _1["content"] }.join("\n") }
  end

  private

  def xhtml(body) = %(<html xmlns="http://www.w3.org/1999/xhtml"><head><title>T</title></head><body>#{body}</body></html>)
end

RSpec.configure { |config| config.include StartedBooks }
