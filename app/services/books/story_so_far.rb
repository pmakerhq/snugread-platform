module Books
  # What helps a user pick up a book again: where they stopped, their last highlights, the chapters behind them and
  # the earlier volumes of the series they finished. With the reading assistant, recaps come with it.
  # Everything comes from Books::ReadText.
  class StorySoFar
    EXCERPT = 900
    HIGHLIGHTS = 3

    # summary: recap of the chapter, nil until it is written.
    Chapter = Data.define(:title, :href, :complete, :summary)

    attr_reader :book

    def initialize(book:, user:, read: ReadText.new(book:, user:))
      @book = book
      @user = user
      @read = read
    end

    def started? = @read.sections.any?

    # Title of the last chapter with text above the page.
    def stopped_in = @read.sections.reverse.find { _1.title.present? }&.title

    # The last paragraphs before the page, in full sentences.
    def excerpt
      sections = @read.prose.last(2)
      text = sections.last&.text.to_s
      text = sections.map(&:text).join("\n") if text.length < EXCERPT / 3
      paragraphs(Sentences.last(text, EXCERPT))
    end

    # The user's last highlights among the text read: after going back, a highlight or a note further on would tell.
    def highlights
      @highlights ||= @user.annotations.where(book: @book).in_reading_order.select { @read.passed?(_1) }.last(HIGHLIGHTS)
    end

    def chapters
      plan.chapters.map do |chapter|
        Chapter.new(title: chapter.title, href: chapter.href, complete: chapter.complete, summary: chapter.steps.filter_map { recaps[_1.digest]&.chapter }.last)
      end
    end

    # The story up to the last recap written, nil without any.
    def summary = written.last&.story

    # Steps of the recap already written, and all of them.
    def progress = [ written.size, plan.steps.size ]

    def complete? = plan.steps.any? && written.size == plan.steps.size

    # Something to ask the assistant for.
    def askable? = Setting.reading_assistant? && plan.steps.any? && !complete?

    def request
      return @request if defined?(@request)

      @request = (@user.assistant_requests.find_by(book: @book, name: "") if Setting.reading_assistant?)
    end

    # The earlier volumes, as stories of their own: their excerpt is how they ended.
    def volumes
      @volumes ||= ReadText.earlier_volumes(book: @book, user: @user).map { self.class.new(book: _1.book, user: @user, read: _1) }
    end

    private

    def plan = @plan ||= RecapPlan.new(@read.prose)

    def recaps
      @recaps ||= Setting.reading_assistant? ? Recap.for(book: @book, user: @user, steps: plan.steps) : {}
    end

    # Recaps from the beginning, without a gap.
    def written = @written ||= plan.steps.map { recaps[_1.digest] }.take_while(&:present?)

    # Files wrap their lines: a line that does not end a sentence goes on with the next one.
    def paragraphs(text)
      text.lines(chomp: true).slice_when { |line, _| line.match?(/(?:[.!?…:]["”’»)\]]*|[。！？][」』”]?)\s*\z/) }.map { _1.join(" ").squish }.compact_blank
    end
  end
end
