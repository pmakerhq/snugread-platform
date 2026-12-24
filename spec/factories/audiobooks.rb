FactoryBot.define do
  # Rows only: SampleAudio writes the files.
  factory :audiobook do
    library
    sequence(:relative_path) { |n| "audio-#{n}.m4b" }
    fingerprint { SecureRandom.hex(32) }
    status { "ready" }
    title { "Emma" }
    author { "Jane Austen" }
    duration { 60.0 }
    tracks { [ { "path" => relative_path, "size" => 1024, "duration" => duration } ] }
    chapters { [ { "title" => "Chapter 1", "start" => 0.0 }, { "title" => "Chapter 2", "start" => 20.0 }, { "title" => "Chapter 3", "start" => 50.0 } ] }
  end
end
