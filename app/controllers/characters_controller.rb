# Names the user has met in the open book: a Turbo Frame of the reader (Books::Characters).
class CharactersController < ApplicationController
  def index
    @characters = Books::Characters.new(book: Book.browsable.find(params[:book_id]), user: Current.user)
  end
end
