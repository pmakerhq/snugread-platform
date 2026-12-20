class LiveUpdatesJob < ApplicationJob
  queue_as :default

  def perform = Books::LiveUpdates.broadcast
end
