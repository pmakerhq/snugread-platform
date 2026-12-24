# The library as neighbourhoods of close books (LibraryMap), as a map or as a list. Absent, menu entry included, without
# an embedding model or while there are too few books to draw one.
class MapsController < ApplicationController
  before_action { raise ActiveRecord::RecordNotFound unless LibraryMap.available? }

  VIEWS = %w[ map list ].freeze

  def show
    @view = params[:view].to_s.presence_in(VIEWS) || "map"
    @places = LibraryMap.places(Current.user)
  end
end
