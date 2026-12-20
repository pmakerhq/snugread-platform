# Cover analysis and thumbnails run in Active Storage's own jobs: like ours (ApplicationJob), they retry
# a locked database instead of failing. Each job class keeps its own handlers, hence the list.
Rails.application.config.after_initialize do
  [ ActiveStorage::AnalyzeJob, ActiveStorage::TransformJob, ActiveStorage::PurgeJob ].each do |job|
    job.retry_on(*ApplicationJob::LOCK_ERRORS, wait: :polynomially_longer, attempts: 10)
  end
end
