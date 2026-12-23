json.data @backups do |backup|
  json.(backup, :id, :file_size)
  json.changes @changes.fetch(backup.id, []) do |change|
    json.(change, :field, :old_value, :new_value)
  end
  json.restored_at backup.restored_at&.iso8601(3)
  json.created_at backup.created_at.iso8601(3)
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
