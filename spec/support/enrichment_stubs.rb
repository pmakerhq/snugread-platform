# Hand-written API responses in spec/fixtures/files/enrichment/ plus generated cover images.
module EnrichmentStubs
  ISBN = "9780141439518".freeze

  def enrichment_fixture(name, ext = "json") = File.read(Rails.root.join("spec/fixtures/files/enrichment/#{name}.#{ext}"))

  def png(width: 120, height: 180)
    Vips::Image.black(width, height).new_from_image([ 90, 120, 200 ]).write_to_buffer(".png")
  end

  def stub_open_library_isbn(isbn = ISBN)
    stub_request(:get, "https://openlibrary.org/api/books").with(query: hash_including("bibkeys" => "ISBN:#{isbn}"))
      .to_return(body: enrichment_fixture("open_library_books"))
    stub_request(:get, "https://openlibrary.org/works/OL66554W.json").to_return(body: enrichment_fixture("open_library_work"))
  end

  # The covers host redirects to archive.org, as the real one does.
  def stub_open_library_cover(url, body: png)
    stub_request(:get, url).to_return(status: 302, headers: { "Location" => "https://archive.org/download/cover.png" })
    stub_request(:get, "https://archive.org/download/cover.png").to_return(status: 302, headers: { "Location" => "https://ia800100.us.archive.org/cover.png" })
    stub_request(:get, "https://ia800100.us.archive.org/cover.png").to_return(body:)
  end

  def stub_google_books(fixture = "google_books_isbn")
    stub_request(:get, "https://www.googleapis.com/books/v1/volumes").with(query: hash_including("q")).to_return(body: enrichment_fixture(fixture))
  end

  def stub_bnf(fixture = "bnf_empty")
    stub_request(:get, "https://catalogue.bnf.fr/api/SRU").with(query: hash_including("query")).to_return(body: enrichment_fixture(fixture, "xml"))
  end
end

RSpec.configure { |config| config.include EnrichmentStubs }
