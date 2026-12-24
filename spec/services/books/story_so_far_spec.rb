require "rails_helper"

RSpec.describe Books::StorySoFar, :library_roots do
  let(:user) { create(:user) }
  let(:book) { started_book }

  def story(reader = user, of: book) = described_class.new(book: of.reload, user: reader)

  def highlight(chapter, text, total)
    create(:annotation, user:, book:, text:, note: "About #{text}", locator: { "href" => "OEBPS/c#{chapter}.xhtml", "locations" => { "totalProgression" => total, "cfi" => "epubcfi(/6/2!/4/2,/1:0,/1:5)" } })
  end

  it "has nothing before the book was opened" do
    expect(story).not_to be_started
    expect(story.excerpt).to eq([])
    expect(story.chapters).to eq([])
  end

  it "gives the last paragraphs before the page and the chapters behind it, nothing further" do
    read_until(user, book, 1, 1)

    expect(story.stopped_in).to eq("Chapter 2")
    expect(story.excerpt.last).to eq("Mr. Darcy danced only once with Mrs. Hurst. Everybody hoped that he would never come there again.")
    expect(story.chapters.map(&:title)).to all(match(/Chapter [12]/))
    expect(story.excerpt.join).not_to match(/scarcity of gentlemen|#{StartedBooks::SPOILERS}/)
  end

  it "gives the last highlights among the text read, also after going back" do
    first = highlight(0, "Netherfield Park is let at last", 0.05)
    second = highlight(1, "danced only once", book.sections.second.start_fraction + 0.001)
    highlight(1, "with no very cordial feelings", book.sections.second.start_fraction + 0.002)
    highlight(2, "Lydia eloped", 0.9)
    read_until(user, book, 1, 1)
    expect(story.highlights).to eq([ first, second ])

    read_until(user, book, 1)
    expect(story.highlights).to eq([ first ])
  end

  it "leaves out printed contents, and the notice and license of Project Gutenberg" do
    chapters = {
      "Title" => [ "This eBook is for the use of anyone.", "*** START OF THE PROJECT GUTENBERG EBOOK MERYTON ***", "It rained in Meryton." ],
      "Contents" => [ "Contents", "The Death of Lydia" ], nil => [ "Table des matières", "La mort de Lydia" ],
      "One" => [ "It stopped.", "*** END OF THE PROJECT GUTENBERG EBOOK MERYTON ***", "START: FULL LICENSE" ], "More" => [ "Most people start at our website." ]
    }
    wrapped = started_book(chapters, title: "Meryton")
    finish(user, wrapped)
    expect(Books::ReadText.new(book: wrapped, user:).prose.map { _1.text.strip }).to eq([ "It rained in Meryton.", "It stopped." ])
    expect(story(of: wrapped).excerpt).to eq([ "It rained in Meryton.", "It stopped." ])
  end

  context "with earlier volumes" do
    it "tells how those finished by this user ended, and forgets one started again" do
      series = Series.for_name("The Bennets", sort_name: "Bennets")
      first, second, third = [ 1, 2, 3 ].map { |number| started_book(title: "Volume #{number}", series:, series_position: number) }
      finish(user, first)
      finish(create(:user), second)
      finish(user, third)
      read_until(user, second, 0, 1)

      volumes = story(of: second).volumes
      expect(volumes.map(&:book)).to eq([ first ])
      expect(volumes.first.excerpt.last).to match(/Elizabeth married Mr. Darcy/)

      read_until(user, first, 0, 1)
      expect(story(of: second).volumes).to eq([])
    end
  end
end
