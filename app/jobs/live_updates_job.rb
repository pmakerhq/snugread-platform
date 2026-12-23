class LiveUpdatesJob < ApplicationJob
  queue_as :default

  def perform(refresh: true) = Books::LiveUpdates.broadcast(refresh:)

  private
    def announce_work = nil
end
