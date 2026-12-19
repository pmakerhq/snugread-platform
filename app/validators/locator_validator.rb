# A Readium Locator stored as JSON (reading progress, bookmarks): an object with an href or locations,
# at most 10 KB once serialized.
class LocatorValidator < ActiveModel::EachValidator
  MAX_BYTES = 10.kilobytes

  def validate_each(record, attribute, value)
    return record.errors.add(attribute, :not_an_object) unless value.is_a?(Hash)

    record.errors.add(attribute, :missing_position) if value["href"].blank? && value["locations"].blank?
    record.errors.add(attribute, :too_large) if value.to_json.bytesize > MAX_BYTES
  end
end
