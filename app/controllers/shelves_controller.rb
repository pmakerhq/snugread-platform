class ShelvesController < ApplicationController
  def show
    @shelf = SmartShelf.find!(params[:id])
    @pagy, @books = pagy(:offset, @shelf.relation.with_card_data, limit: 48)
  end
end
