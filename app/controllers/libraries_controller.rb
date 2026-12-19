class LibrariesController < ApplicationController
  include ReadStatusFilter

  def index
    @libraries = Library.order(:name)
  end

  def show
    @library = Library.find_by!(slug: params[:slug])
    @sort = Book::SORTS.key?(params[:sort]) ? params[:sort] : "title"
    @pagy, @books = pagy(:offset, filter_by_read_status(@library.books.browsable.with_card_data).sorted_by(@sort), limit: 48)
  end
end
