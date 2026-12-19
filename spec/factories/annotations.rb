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
