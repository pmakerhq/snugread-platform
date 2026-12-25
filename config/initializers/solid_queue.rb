# Background work yields the CPU to web requests: every Solid Queue worker runs niced, and so do the
# tools it starts (pdftoppm, tesseract, qpdf inherit it). 0 turns it off.
Rails.application.config.after_initialize do
  SolidQueue.on_worker_start { Process.setpriority(Process::PRIO_PROCESS, 0, ENV.fetch("SNUGREAD_JOBS_NICE", 10).to_i) }
  # An upload cut by a restart must not leave its queues paused.
  SolidQueue.on_start { UploadPause.resume }
end
