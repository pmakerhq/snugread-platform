FactoryBot.define do
  factory :book do
    library
    sequence(:relative_path) { |n| "book-#{n}.epub" }
    format { "epub" }
    file_size { 1024 }
    file_mtime { 1.hour.ago }
    checksum { SecureRandom.hex(32) }
  end
end
