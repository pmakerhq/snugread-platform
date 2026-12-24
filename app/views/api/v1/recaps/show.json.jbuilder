json.partial! "api/v1/recaps/recap", story: @story
json.highlights @story.highlights, partial: "api/v1/highlights/highlight", as: :highlight
json.earlier_volumes @story.volumes, partial: "api/v1/recaps/recap", as: :story
