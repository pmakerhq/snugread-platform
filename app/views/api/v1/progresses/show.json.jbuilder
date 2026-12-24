json.partial! "api/v1/progresses/progress", progress: @progress
if @progress.other
  json.other do
    json.extract! @progress.other, :locator, :device_name
    json.percentage @progress.other[:percentage].to_f
    json.read_at @progress.other[:read_at].iso8601(3)
  end
end
