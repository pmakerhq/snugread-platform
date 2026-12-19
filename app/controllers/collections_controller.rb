# Private to their owner: every lookup goes through Current.user so other users get a 404.
class CollectionsController < ApplicationController
  before_action :set_collection, only: %i[ show edit update destroy ]

  def index
    @pagy, @collections = pagy(:offset, Current.user.collections.order(Arel.sql("name COLLATE NOCASE, id")), limit: 24)
    @counts = CollectionBook.where(collection: @collections).joins(:book).merge(Book.browsable).group(:collection_id).count
    @covers = @collections.index_with { |collection| collection.browsable_books.with_attached_cover.limit(4).to_a }
  end

  def show
    @sort = Collection::SORTS.key?(params[:sort]) ? params[:sort] : "added"
    @pagy, @books = pagy(:offset, @collection.browsable_books(@sort).with_card_data, limit: 48)
  end

  def new
    @collection = Current.user.collections.new
  end

  # With book_id (the book page menu) the collection is created and the book added in one step.
  def create
    @collection = Current.user.collections.new(collection_params)
    @book = Book.browsable.find(params[:book_id]) if params[:book_id].present?

    if @collection.save
      @collection.add(@book) if @book
      if @book && request.format.turbo_stream?
        render "collection_books/create"
      else
        redirect_to (@book ? book_path(@book) : collection_path(@collection)), notice: t(".created")
      end
    elsif @book
      @new_collection = @collection
      if request.format.turbo_stream?
        render "collection_books/create", status: :unprocessable_entity
      else
        redirect_to book_path(@book), alert: @collection.errors.full_messages.to_sentence
      end
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @collection.update(collection_params)
      redirect_to collection_path(@collection), notice: t(".updated")
    else
      render :edit, status: :unprocessable_entity
    end
  end

  # Deletes the grouping only: books stay in their libraries.
  def destroy
    @collection.destroy
    redirect_to collections_path, notice: t(".destroyed")
  end

  private
    def set_collection
      @collection = Current.user.collections.find(params[:id])
    end

    def collection_params
      params.expect(collection: %i[ name description ])
    end
end
