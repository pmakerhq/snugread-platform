json.id job.id
json.kind BackgroundJob.kind_for(job.job.class_name)
json.label job.label
json.book_id job.book&.id
json.library_id job.subject.is_a?(Library) ? job.subject.id : nil
json.subject_name job.subject_name
