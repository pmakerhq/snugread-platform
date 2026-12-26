# The notes other readers shared on a book, that this user has read past: the only way to a note of someone else.
# Books::ReadText decides, so a position that is uncertain gives fewer notes. Nothing says that there are others.
class SharedNotes
  # Only what the author shared: not the row, its id, its dates or its color of the moment.
  Note = Data.define(:id, :author, :text, :note, :locator) do
    def chapter = locator["title"].presence
  end

  def initialize(book:, user:)
    @book = book
    @user = user
  end

  # In reading order.
  def to_a
    @to_a ||= begin
      read = Books::ReadText.new(book: @book, user: @user)
      read.sections # Read in any case: an answer that takes longer would tell that a note waits.
      shared.select { read.passed?(_1) }.map { note(_1) }
    end
  end

  private
    def shared
      return Annotation.none if Demo.enabled?
      return Annotation.none unless Book.browsable.exists?(@book.id)

      Annotation.shared.where(book: @book, user_id: User.active.select(:id)).where.not(user: @user).in_reading_order.preload(:user)
    end

    def note(annotation)
      Note.new(id: annotation.share_token, author: annotation.user.name, text: annotation.text, note: annotation.note, locator: place(annotation.locator))
    end

    # A locator is free-form: what a client may have added stays with its author.
    def place(locator)
      { **locator.slice("href", "type", "title"),
        "locations" => locator["locations"].to_h.slice("cfi", "progression", "totalProgression", "position"),
        "text" => locator["text"].to_h.slice("before", "highlight", "after") }
    end
end
