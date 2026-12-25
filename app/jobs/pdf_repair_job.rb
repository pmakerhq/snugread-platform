require "open3"
require "tmpdir"

# Rewrites a PDF whose cross-reference table is broken (Book#repairable_pdf?) with qpdf, which
# rebuilds the table. The original is backed up first (FileBackups.protect!, the repair history)
# and replaced atomically only once pdf-reader opens the result; the book is then analyzed again.
# The status pill shows "Repairing" while it runs; the outcome is a toast for admins, in the
# locale of the admin who asked.
class PdfRepairJob < ApplicationJob
  queue_as :requested
  limits_concurrency to: 1, key: ->(book, _locale = nil) { book.library_id }, group: "library_files"

  discard_on ActiveJob::DeserializationError

  QPDF_TIMEOUT = 300

  class Failed < StandardError; end

  def perform(book, locale = nil)
    book.track(:repairing)
    repair(book)
    book.update!(status: :pending, error_message: nil, activity: nil)
    BookAnalysisJob.perform_later(book)
    toast(book, :success, locale)
  rescue *LOCK_ERRORS
    raise
  rescue StandardError => e
    Rails.logger.warn("PdfRepairJob: book #{book.id}: #{e.class}: #{e.message}")
    book.track(nil)
    # The problem files row showed the pill: back to its buttons.
    if book.failed?
      Turbo::StreamsChannel.broadcast_replace_to "problem_files", target: ActionView::RecordIdentifier.dom_id(book, :problem),
        html: ApplicationController.render(ProblemFileRowComponent.new(book:), layout: false)
    end
    Turbo::StreamsChannel.broadcast_refresh_to [ book, :metadata ]
    toast(book, :danger, locale)
  end

  private

  def repair(book)
    raise Failed, "not repairable" unless book.repairable_pdf? && book.library.writable?

    path = book.absolute_path
    raise Failed, "file changed since the last scan" unless File.file?(path) && FileBackups.sha256(path) == book.checksum

    backup = FileBackups.protect!(path, reason: "repair", details: { tool: "qpdf" }) do |temp|
      # qpdf works on copies named *.pdf in the system temp folder: distribution AppArmor profiles
      # (Ubuntu) only let it read and write such files under /tmp, /mnt, /media and home folders.
      Dir.mktmpdir("snugread-qpdf") do |dir|
        input, output = File.join(dir, "in.pdf"), File.join(dir, "out.pdf")
        FileUtils.cp(path, input)
        _out, err, status = Extractors::Pdf.run("qpdf", "--object-streams=preserve", input, output, timeout: QPDF_TIMEOUT)
        # Exit code 3: written with warnings, the expected outcome for a rebuilt table.
        unless status && [ 0, 3 ].include?(status.exitstatus)
          raise Failed, "qpdf exited #{status&.exitstatus.inspect}: #{err.to_s.lines.last.to_s.strip.presence || 'not installed'}"
        end

        PDF::Reader.new(output).page_count
        FileUtils.cp(output, temp)
      end
    end
    backup.update!(book: book)
    stat = File.stat(path)
    # What the scanner compares, so the next scan sees no change.
    book.update!(checksum: FileBackups.sha256(path), file_size: stat.size, file_mtime: stat.mtime.floor(6))
  end

  def toast(book, tone, locale)
    locale = I18n.available_locales.map(&:to_s).include?(locale.to_s) ? locale : I18n.default_locale
    I18n.with_locale(locale) do
      name = book.title.presence || File.basename(book.relative_path)
      title = tone == :success ? I18n.t("pdf_repairs.toast.repaired", title: name) : I18n.t("pdf_repairs.toast.failed", title: name)
      Turbo::StreamsChannel.broadcast_append_to [ "activity", "admin" ], target: "toasts",
        html: ApplicationController.render(Sr::ToastComponent.new(title:, tone:), layout: false)
    end
  end
end
