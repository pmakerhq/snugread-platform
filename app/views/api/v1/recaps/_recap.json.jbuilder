json.book_id story.book.id
json.title story.book.title
json.series_position story.book.series_position&.to_f
json.started story.started?
json.(story, :stopped_in, :excerpt, :summary)
json.chapters story.chapters, :title, :href, :complete, :summary
json.partial! "api/v1/shared/assistant", request: story.request, askable: story.askable?, steps: story.progress
