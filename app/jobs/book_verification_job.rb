# Re-checks a book's "verified" badge (Books::Verification), which reads the file: kept off the request
# of the review queue's answers so Accept and Reject return at once.
class BookVerificationJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(book) = Books::Verification.refresh(book)
end
