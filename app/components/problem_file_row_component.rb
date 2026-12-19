class ProblemFileRowComponent < ApplicationComponent
  def initialize(book:, queued: false)
    @book = book
    @queued = queued
  end

  private
    attr_reader :book

    def queued? = @queued || book.pending?
    def attempted_at = book.analyzed_at || book.updated_at
end
