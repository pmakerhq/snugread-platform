job_partial = "api/v1/admin/activities/job"

json.attention @attention.to_h
json.available @available
json.running(@running || []) do |job|
  json.partial! job_partial, job: job
  json.started_at job.started_at.iso8601(3)
end
json.waiting(@waiting || []) do |kind|
  json.kind BackgroundJob.kind_for(kind.class_name)
  json.label kind.label
  json.count kind.count
  json.jobs kind.jobs, partial: job_partial, as: :job
end
json.scheduled(@scheduled || []) do |job|
  json.partial! job_partial, job: job
  json.wait_reason job.wait_reason
  json.scheduled_at job.scheduled_at.iso8601(3)
end
json.failed(@failed || []) do |job|
  json.partial! job_partial, job: job
  json.failure_reason job.failure_reason
  json.technical_error job.technical_error
  json.failed_at job.execution.created_at.iso8601(3)
end
json.finished(@finished || []) do |job|
  json.partial! job_partial, job: job
  json.finished_at job.finished_at.iso8601(3)
  json.duration job.duration.to_f.round(3)
end
