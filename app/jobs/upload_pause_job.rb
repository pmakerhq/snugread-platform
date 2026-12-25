# Resumes the queues UploadPause holds once no file arrived for a while (closed tab, lost network).
class UploadPauseJob < ApplicationJob
  queue_as :default

  def perform
    UploadPause.release || UploadPause.check_later
  end

  private
    def announce_work = nil
end
