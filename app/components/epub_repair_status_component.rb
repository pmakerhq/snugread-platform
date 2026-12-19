# Status pill of an EPUB repair: icon and word, never color alone.
class EpubRepairStatusComponent < ApplicationComponent
  LOOKS = {
    "pending" => [ "arrow-path", "sr-pill--info" ],
    "repaired" => [ "check-circle", "sr-pill--success" ],
    "nothing_to_fix" => [ "check", "" ],
    "skipped_read_only" => [ "lock-closed", "sr-pill--warning" ],
    "failed" => [ "exclamation-circle", "sr-pill--danger" ]
  }.freeze

  def initialize(status:)
    @status = status.to_s
  end

  def call
    icon, modifier = LOOKS.fetch(@status)
    tag.span(safe_join([ sr_icon(icon), t("epub_repairs.status.#{@status}") ]), class: class_names("sr-pill", modifier))
  end
end
