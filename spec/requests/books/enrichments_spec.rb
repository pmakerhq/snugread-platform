require "rails_helper"

RSpec.describe "Book enrichment", :library_roots do
  let(:book) { create(:book, library: create(:library), status: "ready", title: "Emma") }

  context "when signed in as admin" do
    before { sign_in_as(create(:user, :admin)) }

    it "enqueues the job and answers with the Looking up status" do
      expect { post book_enrichment_path(book), as: :turbo_stream }.to have_enqueued_job(MetadataEnrichmentJob).with(book.id)

      expect(response).to have_http_status(:accepted)
      expect(response.body).to include("Looking up").and include(%(target="enrichment_book_#{book.id}"))
    end

    it "redirects with a notice without Turbo" do
      post book_enrichment_path(book)
      expect(response).to redirect_to(book_path(book))
    end

    it "shows the button on the book page, with the source hint of enriched fields" do
      book.update!(publisher: "Penguin Classics", metadata_sources: { "publisher" => "open_library" })
      get book_path(book)
      expect(response.body).to include("Find missing metadata").and include("from Open Library")
    end

    it "shows how the ISBN was identified" do
      book.update!(isbn: "9780141439518", metadata_sources: { "isbn" => "isbn_barcode" })
      get book_path(book)
      expect(response.body).to include("read from the barcode")
    end

    it "is rate limited" do
      11.times { post book_enrichment_path(book) }
      expect(response).to have_http_status(:too_many_requests)
    end
  end

  context "when signed in as member" do
    before { sign_in_as(create(:user)) }

    it "is forbidden and the page has no button" do
      expect { post book_enrichment_path(book) }.not_to have_enqueued_job(MetadataEnrichmentJob)
      expect(response).to have_http_status(:forbidden)

      get book_path(book)
      expect(response.body).not_to include("Find missing metadata")
    end
  end

  it "requires a session" do
    create(:user)
    post book_enrichment_path(book)
    expect(response).to redirect_to(new_session_path)
  end
end
