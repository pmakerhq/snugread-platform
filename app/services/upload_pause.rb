# Whole-file background work (analysis, scans, indexing) waits while books are being uploaded: on a small
# server it takes the disk and the CPU the upload needs. The queues are paused, so a running job ends first.
# Nothing stays paused for long: the last upload resumes them, UploadPauseJob does it after an interrupted
# one, and so does a restart (config/initializers/solid_queue.rb).
module UploadPause
  QUEUES = %w[ analysis search ].freeze

  class << self
    def hold
      safely do
        next if QUEUES.all? { SolidQueue::Queue.new(_1).paused? }

        QUEUES.each { SolidQueue::Queue.new(_1).pause }
        check_later unless SolidQueue::ScheduledExecution.joins(:job).exists?(job: { class_name: "UploadPauseJob" })
      end
    end

    # False while another file is on its way.
    def release
      return false if ResumableUpload.active?

      safely { resume }
      true
    end

    def resume = QUEUES.each { SolidQueue::Queue.new(_1).resume }
    def check_later = UploadPauseJob.set(wait: ResumableUpload::IDLE).perform_later

    private
      # A busy queue database never fails an upload.
      def safely
        yield if BackgroundJob.available?
      rescue ActiveRecord::ActiveRecordError => e
        Rails.logger.warn("UploadPause: #{e.class}: #{e.message}")
      end
  end
end
