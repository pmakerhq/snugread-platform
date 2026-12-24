# After a note was shared, changed or withdrawn: refreshes the open pages of the readers who have read past it, and of
# nobody else, since a page that refreshes for no visible reason would be a hint. A job, so that the time it takes does
# not tell the author how many people read the book.
class SharedNoteJob < ApplicationJob
  self.log_arguments = false
  # A refresh that is lost only waits for the next page.
  discard_on StandardError

  # The passage is given, not the note: it may be deleted by now.
  def perform(book_id, author_id, locator, text)
    book = Book.browsable.find_by(id: book_id) or return
    passage = Annotation.new(locator:, text:)
    readers = User.active.where.not(id: author_id).where(id: book.reading_progresses.select(:user_id))
      .or(User.active.where.not(id: author_id).where(id: book.read_statuses.select(:user_id)))
    ReadingTogether.refresh(readers.select { Books::ReadText.new(book:, user: _1).passed?(passage) })
  end

  private
    # Neither in the header nor on the Activity page (BackgroundJob::HIDDEN): who shares what is not for the admin.
    def announce_work = nil
end
