# == Schema Information
#
# Table name: annotations
#
#  id          :integer          not null, primary key
#  color       :string           default("yellow"), not null
#  locator     :json             not null
#  note        :text
#  share_token :string(22)
#  text        :text             not null
#  uuid        :string(36)
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  book_id     :integer          not null
#  user_id     :integer          not null
#
# Indexes
#
#  index_annotations_on_book_id                 (book_id)
#  index_annotations_on_share_token             (share_token) UNIQUE
#  index_annotations_on_user_id_and_book_id     (user_id,book_id)
#  index_annotations_on_user_id_and_updated_at  (user_id,updated_at)
#  index_annotations_on_user_id_and_uuid        (user_id,uuid) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id)
#
FactoryBot.define do
  factory :annotation do
    user
    book { association :book, format: "epub", status: "ready" }
    text { "the sea began to roar" }
    color { "yellow" }
    locator do
      { "href" => "OEBPS/ch1.xhtml", "type" => "application/xhtml+xml", "title" => "Chapter 1",
        "locations" => { "totalProgression" => 0.2, "cfi" => "epubcfi(/6/4!/4/2/18,/1:35,/1:52)" },
        "text" => { "before" => "The wind rose and ", "highlight" => "the sea began to roar", "after" => " against the rocks." } }
    end
  end
end
