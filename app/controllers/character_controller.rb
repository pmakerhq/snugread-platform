# One name in the passages the user has read, and who that is according to the reading assistant.
class CharacterController < ApplicationController
  PER_PAGE = 20

  rate_limit to: 20, within: 1.minute, only: :create, by: -> { Current.user&.id || request.remote_ip }

  before_action :set_name

  def show
    @pagy, @passages = pagy(:offset, @characters.passages(@name.label), limit: PER_PAGE, raise_range_error: false)
    @request = @characters.request(@name)
  end

  def create
    AssistantRequest.ask(user: Current.user, book: @characters.book, name: @name.label) if Setting.reading_assistant? && @characters.passages(@name.label).any?
    redirect_to book_character_path(@characters.book, name: @name.label), status: :see_other
  end

  private
    def set_name
      @characters = Books::Characters.new(book: Book.browsable.find(params[:book_id]), user: Current.user)
      @name = @characters.find(params[:name].to_s)
      redirect_to book_characters_path(@characters.book), status: :see_other unless @name
    end
end
