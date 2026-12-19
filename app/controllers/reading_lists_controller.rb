# Private to their owner: every lookup goes through Current.user so other users get a 404.
class ReadingListsController < ApplicationController
  before_action :set_reading_list, only: %i[ show edit update destroy ]

  def index
    @pagy, @reading_lists = pagy(:offset, Current.user.reading_lists.order(Arel.sql("name COLLATE NOCASE, id")), limit: 24)
    @counts = ReadingListItem.where(reading_list: @reading_lists).joins(:book).merge(Book.browsable).group(:reading_list_id).count
    @covers = @reading_lists.index_with { |list| list.books.browsable.with_attached_cover.reorder("reading_list_items.position").first }
  end

  def show
    @items = @reading_list.reading_list_items.includes(book: [ :authors, { cover_attachment: :blob } ])
  end

  def new
    @reading_list = Current.user.reading_lists.new
  end

  # With book_id (the book page menu) the list is created and the book appended in one step.
  def create
    @reading_list = Current.user.reading_lists.new(reading_list_params)
    @book = Book.browsable.find(params[:book_id]) if params[:book_id].present?

    if @reading_list.save
      @reading_list.add(@book) if @book
      if @book && request.format.turbo_stream?
        render "reading_list_items/create"
      else
        redirect_to (@book ? book_path(@book) : reading_list_path(@reading_list)), notice: t(".created")
      end
    elsif @book
      @new_reading_list = @reading_list
      if request.format.turbo_stream?
        render "reading_list_items/create", status: :unprocessable_entity
      else
        redirect_to book_path(@book), alert: @reading_list.errors.full_messages.to_sentence
      end
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @reading_list.update(reading_list_params)
      redirect_to reading_list_path(@reading_list), notice: t(".updated")
    else
      render :edit, status: :unprocessable_entity
    end
  end

  # Deletes the list only: books stay in their libraries.
  def destroy
    @reading_list.destroy
    redirect_to reading_lists_path, notice: t(".destroyed")
  end

  private
    def set_reading_list
      @reading_list = Current.user.reading_lists.find(params[:id])
    end

    def reading_list_params
      params.expect(reading_list: %i[ name description ])
    end
end
