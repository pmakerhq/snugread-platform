# A Readium Locator stored as JSON (reading progress, bookmarks): an object with an href or locations,
# at most 10 KB once serialized. Documented fields must have the type the OpenAPI schema gives them, or be
# null; unknown fields are kept as they are.
class LocatorValidator < ActiveModel::EachValidator
  MAX_BYTES = 10.kilobytes
  STRINGS = ->(value) { value.is_a?(Array) && value.all?(String) }
  TYPES = {
    "href" => String, "type" => String, "title" => String,
    "locations" => { "progression" => Numeric, "totalProgression" => Numeric, "position" => Integer, "fragments" => STRINGS, "cfi" => String },
    "text" => { "before" => String, "highlight" => String, "after" => String }
  }.freeze

  def validate_each(record, attribute, value)
    return record.errors.add(attribute, :not_an_object) unless value.is_a?(Hash)

    record.errors.add(attribute, :missing_position) if value["href"].blank? && value["locations"].blank?
    record.errors.add(attribute, :too_large) if value.to_json.bytesize > MAX_BYTES
    mistyped_fields(value, TYPES).each { |field| record.errors.add(attribute, :wrong_type, field: field) }
  end

  private
    def mistyped_fields(object, types)
      types.flat_map do |key, type|
        value = object[key]
        if value.nil? then []
        elsif type.is_a?(Hash) && value.is_a?(Hash) then mistyped_fields(value, type).map { |field| "#{key}.#{field}" }
        else type === value ? [] : [ key ]
        end
      end
    end
end
