# == Schema Information
#
# Table name: reading_progresses
#
#  id               :integer          not null, primary key
#  device_name      :string(100)
#  locator          :json             not null
#  percentage       :decimal(5, 4)    default(0.0), not null
#  recap_offered_at :datetime
#  read_at          :datetime
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  book_id          :integer          not null
#  user_id          :integer          not null
#
# Indexes
#
#  index_reading_progresses_on_book_id                 (book_id)
#  index_reading_progresses_on_user_id                 (user_id)
#  index_reading_progresses_on_user_id_and_book_id     (user_id,book_id) UNIQUE
#  index_reading_progresses_on_user_id_and_updated_at  (user_id,updated_at)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id)
#
FactoryBot.define do
  factory :reading_progress do
    user
    book
    locator { { "href" => "OEBPS/ch1.xhtml", "locations" => { "totalProgression" => 0.42, "cfi" => "epubcfi(/6/4!/4/2)" } } }
    percentage { 0.42 }
    device_name { "Firefox on macOS" }
  end
end
