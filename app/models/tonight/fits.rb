# "How long do you have?": things to read that fit in some minutes, at the user's measured pace (ReadingPace).
# First where the current books and the next volumes can stop: at their end, else at the end of a chapter. Then
# whole short books. When nothing fits, a number of pages of the book suggested tonight.
class Tonight::Fits
  CHOICES = [ 15, 25, 45, 60 ].freeze
  SIZE = 3
  # Places among SIZE for the books the user is in the middle of.
  STARTED = 2
  # Positions are stored with four decimals, and time left with minutes: less than this is no chapter.
  EPSILON = 0.0005

  # kind: book (the whole of it), rest (up to its end), chapter (the end of the current one), chapters (count of
  # them, the current one included), pages (count of them). measured: at the user's own pace, else an average one.
  Fit = Data.define(:book, :kind, :count, :minutes, :measured) do
    def to_s = I18n.t("tonight.fits.#{kind == :book && book.comic? ? :comic : kind}", count:)
  end

  def initialize(tonight, minutes)
    @tonight = tonight
    @limit = minutes
  end

  def to_a
    started = tonight.recent.map(&:book)
    fits = started.lazy.filter_map { stopping_place(_1) }.first(STARTED)
    fits += short_books(SIZE - fits.size, except: started)
    # A long chapter is no reason to leave the current book out.
    current = started.find { position(_1) }
    fits = [ pages(current), *fits ].compact.first(SIZE) if current && fits.none? { _1.book == current }
    return fits if fits.any? || tonight.suggestion.nil?

    book = tonight.suggestion.book
    [ stopping_place(book) || pages(book) ].compact
  end

  private
    attr_reader :tonight

    def pace = tonight.pace

    def position(book)
      @positions ||= tonight.progresses_of(tonight.recent.map { _1.book.id } | [ tonight.suggestion&.book&.id ])
      progress = @positions[book.id]
      # Read to the end and opened again: from the start.
      progress if progress && progress.percentage < ReadStatus::FINISHED_AT
    end

    def stopping_place(book)
      progress = position(book)
      left = pace.minutes(book, 1 - (progress&.percentage || 0)) or return
      return fit(book, progress ? :rest : :book, left) if left <= @limit

      chapters(book, progress) if progress && book.reflowable?
    end

    # As many ends of chapter as the time allows. A chapter starts at a section the table of contents names. No title
    # is given: those ahead of the reader would tell what happens.
    def chapters(book, progress)
      rows = book.sections.pluck(:href, :title, :start_fraction, :end_fraction, :characters)
      index = current_section(rows, progress) or return

      row = rows[index]
      unread = ((row[3] - progress.percentage.to_f) / (row[3] - row[2])).clamp(0, 1)
      total = rows.sum(&:last).nonzero? or return
      size = characters = 0
      ends = rows[index..].each_with_index.filter_map do |(_, _, from, to, length), offset|
        part = offset.zero? ? unread : 1
        size += (to - from) * part
        characters += length * part
        # Bytes and characters disagree on sections full of markup or pictures: the longer one is safe.
        [ size, characters.fdiv(total) ].max if rows[index + offset + 1]&.second.present?
      end
      ends = ends.drop_while { _1 < EPSILON }.map { pace.minutes(book, _1) }.take_while { _1 <= @limit }
      fit(book, ends.one? ? :chapter : :chapters, ends.last, ends.size) if ends.any?
    end

    # A position measured by another app, or in another file, does not say which chapter it is in.
    def current_section(rows, progress)
      href = CGI.unescapeURIComponent(progress.locator["href"].to_s.delete_prefix("/").split("#").first.to_s)
      rows.index { |name, _, from, to| name == href && to > from && progress.percentage.between?(from - EPSILON, to + EPSILON) }
    end

    # The longest that fit, one text and one comic in turn; those the user marked "To read" first.
    def short_books(count, except:)
      return [] unless count.positive?

      planned = short(tonight.books.with_read_status(tonight.user, :to_read), except:)
      found = planned.size < count ? (planned + short(Tonight.series_starts(tonight.untouched), except:)) : planned
      found.first(count).map { fit(_1, :book, pace.minutes(_1)) }
    end

    def short(books, except:)
      texts, comics = [ false, true ].map do |comic|
        most = (@limit / pace.factor(comic:)).floor
        pictures = "(books.format IN ('cbz', 'cbr') OR (books.format = 'pdf' AND books.image_only))"
        books.where(comic ? pictures : "NOT #{pictures}").where.not(id: except)
          .where(estimated_reading_minutes: 1..most).order(estimated_reading_minutes: :desc, id: :desc).limit(SIZE).to_a
      end
      (texts.size > comics.size ? texts.zip(comics) : comics.zip(texts).map(&:reverse)).flatten.compact
    end

    def pages(book)
      progress = position(book)
      total, = Books::ReadingTime.pages_for(book)
      minutes = pace.minutes(book)
      return unless total && minutes&.positive?

      count = (total * @limit / (book.estimated_reading_minutes * pace.factor(comic: book.comic_like?))).floor
      left = (total * (1 - (progress&.percentage || 0))).floor
      fit(book, :pages, @limit, [ count, left ].min) if [ count, left ].min.positive?
    end

    def fit(book, kind, minutes, count = 1) = Fit.new(book:, kind:, count:, minutes:, measured: pace.measured?(book))
end
