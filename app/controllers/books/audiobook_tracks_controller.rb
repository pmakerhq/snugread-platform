module Books
  # One audio file of an audiobook, with Range support.
  class AudiobookTracksController < ApplicationController
    include AudiobookReading

    before_action :set_audiobook

    def show
      send_track || head(:not_found)
    end
  end
end
