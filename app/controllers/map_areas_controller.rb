# One neighbourhood of the map: its books, the most typical first, and the neighbourhoods around it.
class MapAreasController < ApplicationController
  include ReadStatusFilter

  before_action { raise ActiveRecord::RecordNotFound unless LibraryMap.available? }

  AROUND = 4

  def show
    @area = MapArea.find(params[:id])
    @pagy, @books = pagy(:offset, filter_by_read_status(@area.typical.with_card_data), limit: 48)
    places = LibraryMap.places(Current.user).index_by(&:area)
    @around = places.fetch(@area).close_to.first(AROUND).map { places.fetch(it) }
  end
end
