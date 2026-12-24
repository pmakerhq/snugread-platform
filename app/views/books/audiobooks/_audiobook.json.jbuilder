# What a player needs. track_url: a lambda, the web and the API have their own addresses.
alignment = audiobook.alignment
sentences = audiobook.sentences

json.(audiobook, :id, :title, :author, :duration, :status)
json.error audiobook.error_code
json.precision sentences.any? ? "sentence" : "estimate"
json.tracks audiobook.tracks.each_with_index.to_a do |track, number|
  json.url track_url.(number)
  json.content_type audiobook.content_type(number)
  json.duration track["duration"]
  json.size track["size"]
end
json.chapters audiobook.chapters do |chapter|
  json.(chapter, "title", "start")
end
json.places audiobook.agreed_places
json.sentences sentences
if alignment
  json.alignment do
    json.status alignment.lost? ? "stopped" : alignment.status
    json.share alignment.share.round(4)
    json.seconds_left alignment.seconds_left&.round
    json.error alignment.error_code
  end
else
  json.alignment nil
end
json.updated_at audiobook.updated_at.iso8601(3)
