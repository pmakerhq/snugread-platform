json.identifier Setting.instance.server_identifier
json.can_send_email Snugread.mail_configured?
json.max_upload_size BookUpload.max_size
json.upload_formats Book.formats.keys
json.finished_percentage ReadStatus::FINISHED_AT
json.features Api::V1::ServersController::FEATURES
