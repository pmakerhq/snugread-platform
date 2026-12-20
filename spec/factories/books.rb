# == Schema Information
#
# Table name: books
#
#  id                        :integer          not null, primary key
#  activity                  :string
#  ai_suggestion             :json
#  analyzed_at               :datetime
#  checksum                  :string(64)       not null
#  description               :text
#  duplicate_key             :string
#  enriched_at               :datetime
#  error_message             :text
#  estimated_reading_minutes :integer
#  file_mtime                :datetime         not null
#  file_size                 :bigint           not null
#  format                    :string           not null
#  identified_at             :datetime
#  image_only                :boolean          default(FALSE), not null
#  isbn                      :string
#  language                  :string
#  locked_fields             :json             not null
#  metadata_sources          :json             not null
#  page_count                :integer
#  published_on              :date
#  publisher                 :string
#  relative_path             :string           not null
#  removed_at                :datetime
#  search_indexed_at         :datetime
#  series_position           :decimal(8, 2)
#  sort_title                :string
#  status                    :string           default("pending"), not null
#  title                     :string
#  verified_at               :datetime
#  word_count                :integer
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  library_id                :integer          not null
#  series_id                 :integer
#
# Indexes
#
#  index_books_on_checksum                                  (checksum)
#  index_books_on_duplicate_key                             (duplicate_key)
#  index_books_on_estimated_reading_minutes                 (estimated_reading_minutes)
#  index_books_on_isbn                                      (isbn)
#  index_books_on_library_id                                (library_id)
#  index_books_on_library_id_and_created_at                 (library_id,created_at)
#  index_books_on_library_id_and_relative_path              (library_id,relative_path) UNIQUE
#  index_books_on_library_id_and_removed_at_and_sort_title  (library_id,removed_at,sort_title)
#  index_books_on_series_id                                 (series_id)
#  index_books_on_series_id_and_series_position             (series_id,series_position)
#  index_books_on_status                                    (status)
#  index_books_on_status_and_library_id                     (status,library_id)
#  index_books_on_updated_at_and_id                         (updated_at,id)
#
# Foreign Keys
#
#  library_id  (library_id => libraries.id)
#  series_id   (series_id => series.id)
#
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
