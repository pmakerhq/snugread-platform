# A Solid Queue job told in plain words for the admin Activity page: what it does, on which book or
# library, why it waits and why it failed. Reads the queue tables only; labels live in background_jobs.*.
class BackgroundJob
  LISTED = 20
  # They refresh open pages about once a second while books change: noise, not work. A shared note concerns its readers only.
  HIDDEN = %w[ LiveUpdatesJob SharedNoteJob UploadPauseJob Turbo::Streams::ActionBroadcastJob Turbo::Streams::BroadcastJob Turbo::Streams::BroadcastStreamJob ].freeze
  # Jobs whose first argument is a book id rather than a Book record.
  BOOK_ID_JOBS = %w[ ComicPageHashJob DuplicateDetectionJob MetadataEnrichmentJob SearchIndexJob ].freeze
  # Records a job can be about, by the class name stored in its GlobalID argument.
  SUBJECTS = { "Book" => Book, "Library" => Library, "Audiobook" => Audiobook }.freeze
  DATABASE_BUSY = /BusyException|StatementTimeout|database is locked/
  UNREACHABLE = /Net::ReadTimeout|Net::OpenTimeout|Errno::ECONNREFUSED|Errno::ECONNRESET|SocketError|OpenSSL::SSL/

  Kind = Data.define(:class_name, :count, :jobs) do
    def label = jobs.first&.label || BackgroundJob.label_for(class_name)
  end

  # Unfinished jobs of one kind, for the header indicator. progress: [ done, total ] books, bulk operations only.
  Work = Data.define(:class_name, :count, :progress) do
    def label = BackgroundJob.label_for(class_name)
  end

  class << self
    # Development runs jobs in-process (async adapter): there are no queue tables to read.
    def available? = SolidQueue::Job.table_exists?

    def running = wrap(SolidQueue::ClaimedExecution.includes(:job).order(:created_at).limit(LISTED))

    # Ready jobs and jobs blocked by a concurrency limit, per kind, the largest first.
    def waiting
      ready = SolidQueue::Job.where(id: SolidQueue::ReadyExecution.select(:job_id))
      jobs = ready.or(SolidQueue::Job.where(id: SolidQueue::BlockedExecution.select(:job_id))).where.not(class_name: HIDDEN)
      jobs.group(:class_name).count.sort_by { |_, count| -count }.map do |class_name, count|
        Kind.new(class_name:, count:, jobs: wrap(jobs.where(class_name:).order(:id).limit(LISTED)))
      end
    end

    # Running and waiting jobs per kind, the largest first. Delayed jobs are left out: nothing happens until their time.
    def work
      return [] unless available?

      executions = [ SolidQueue::ClaimedExecution, SolidQueue::ReadyExecution, SolidQueue::BlockedExecution ]
      jobs = executions.map { SolidQueue::Job.where(id: it.select(:job_id)) }.reduce(:or).where.not(class_name: HIDDEN)
      jobs.group(:class_name).count.sort_by { |_, count| -count }.map do |class_name, count|
        Work.new(class_name:, count:, progress: (bulk_progress(jobs) if class_name == "BulkOperationJob"))
      end
    end

    def scheduled = wrap(SolidQueue::ScheduledExecution.includes(:job).where.not(job: { class_name: HIDDEN }).order(:scheduled_at).limit(LISTED))
    def failed = wrap(SolidQueue::FailedExecution.includes(:job).order(created_at: :desc).limit(LISTED))
    def failed_count = available? ? SolidQueue::FailedExecution.count : 0

    # A job that failed for good, by job id.
    def find_failed(id)
      execution = SolidQueue::FailedExecution.find_by(job_id: id)
      new(execution.job, execution:) if execution
    end

    def finished = wrap(SolidQueue::Job.finished.where.not(class_name: HIDDEN).order(finished_at: :desc).limit(LISTED))

    # Stable name of a job class, also its label key.
    def kind_for(class_name) = class_name.underscore.tr("/", "_")

    def label_for(class_name)
      I18n.t(kind_for(class_name), scope: "background_jobs.kinds", default: class_name.demodulize.underscore.humanize)
    end

    private
      def bulk_progress(jobs)
        ids = jobs.where(class_name: "BulkOperationJob").map { GlobalID.parse(it.arguments["arguments"].first["_aj_globalid"])&.model_id }
        operations = BulkOperation.where(id: ids)
        [ operations.sum { it.succeeded_count + it.failed_count }, operations.sum { it.book_ids.size } ]
      end

      # Executions or jobs, with the books and libraries they name loaded in one query per model.
      def wrap(records)
        pairs = records.map { |record| record.is_a?(SolidQueue::Job) ? [ record, nil ] : [ record.job, record ] }
        refs = pairs.to_h { |job, _| [ job.id, reference(job) ] }
        found = refs.values.compact.group_by(&:first).flat_map { |model, list| SUBJECTS.fetch(model).where(id: list.map(&:last)).to_a }
                    .index_by { |record| [ record.class.name, record.id ] }
        pairs.map { |job, execution| new(job, execution:, subject: found[refs[job.id]]) }
      end

      def reference(job)
        argument = Array(job.arguments["arguments"]).first
        if argument.is_a?(Hash) && (gid = GlobalID.parse(argument["_aj_globalid"])) && SUBJECTS.key?(gid.model_name)
          [ gid.model_name, gid.model_id.to_i ]
        elsif argument.is_a?(Integer) && BOOK_ID_JOBS.include?(job.class_name)
          [ "Book", argument ]
        end
      end
  end

  attr_reader :job, :execution, :subject

  def initialize(job, execution: nil, subject: nil)
    @job = job
    @execution = execution
    @subject = subject
  end

  delegate :id, :scheduled_at, :finished_at, to: :job

  def label = self.class.label_for(job.class_name)
  def book = (subject if subject.is_a?(Book))
  def started_at = execution.created_at

  def subject_name
    case subject
    when Book then subject.title.presence || File.basename(subject.relative_path, ".*")
    when Library, Audiobook then subject.name
    end
  end

  # Both take a failed job off the list.
  def retry
    execution.retry
    Attention.changed
  end

  def discard
    execution.discard
    Attention.changed
  end

  # Why a scheduled job waits: a metadata provider cooling down, a busy database or file, a retry, or a plain delay.
  def wait_reason
    return :cooling_down if job.class_name == "MetadataEnrichmentJob" && Array(job.arguments["arguments"]).second.to_i.positive?

    error = job.arguments["exception_executions"].to_h.keys.join(" ")
    if error.match?(DATABASE_BUSY) then :database_busy
    elsif error.include?("EBUSY") then :file_busy
    elsif error.present? then :retrying
    else :later
    end
  end

  def failure_reason
    case technical_error
    when DATABASE_BUSY then :database_busy
    when UNREACHABLE then :unreachable
    when /Errno::ENOENT/ then :missing_file
    when /Errno::EACCES|Errno::EROFS/ then :permission
    else :unexpected
    end
  end

  def technical_error = "#{execution.exception_class}: #{execution.message}".truncate(500)

  # From the time it was due to the time it finished: Solid Queue does not record when it started.
  def duration = finished_at - scheduled_at
end
