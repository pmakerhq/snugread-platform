module Books
  # What the dictionaries say about a word, in the "Look up" sheet of the reader.
  class DefinitionsController < ApplicationController
    # A word may be sent to Wiktionary: nobody reads faster than this.
    rate_limit to: 60, within: 1.minute, by: -> { Current.user.id }

    def index
      @book = Book.browsable.find(params[:book_id])
      @lookup = Dictionaries::Lookup.new(params[:word], book: @book)
      render layout: false
    end
  end
end
