# A library large enough to have a map, with its vectors: eight books of each of four kinds.
module LibraryMaps
  KINDS = { "A whale" => "Whaling", "A murder" => "Detective stories", "A wedding" => "Love stories", "A garden" => "Gardening" }.freeze

  def drawn_library(library = Library.first || create(:library))
    use_embeddings
    32.times do |index|
      about, subject = KINDS.to_a[index % 4]
      create(:book, library:, status: "ready", title: "#{about}, volume #{(index / 4) + 1}", search_indexed_at: Time.current).tags << Tag.for_name(subject)
    end
    BookMeaning.describe(BookMeaning.missing.to_a)
    LibraryMap.refresh
  end

  def area(name) = MapArea.all.find { it.name == name }
end

RSpec.configure { |config| config.include LibraryMaps }
