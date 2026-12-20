require "rails_helper"

RSpec.describe "Review queue", :backup_root, :library_roots do
  let(:library) { create(:library) }
  let(:path) { Pathname(library.path).join("Unknown/ariol.epub") }
  let!(:book) do
    sample_books.epub(path, title: "ariol", author: "Unknown")
    create(:book, library:, relative_path: "Unknown/ariol.epub", title: "ariol", status: "ready", checksum: Digest::SHA256.file(path).hexdigest,
                  file_size: path.size, file_mtime: path.mtime, metadata_sources: { "title" => "path", "authors" => "ai" },
                  ai_suggestion: { "title" => "Les trois baudets", "authors" => [ "Emmanuel Guibert" ], "series" => "Ariol",
                                   "series_position" => "1", "confidence" => "medium" })
  end

  before { book.book_authors.create!(author: Author.for_name("Guess Who"), position: 0) }

  it "is refused to members" do
    sign_in_as(create(:user))
    get reviews_path
    expect(response).to have_http_status(:forbidden)
  end

  context "when signed in as admin" do
    before { sign_in_as(create(:user, :admin)) }

    it "shows the suggestion beside the current values, with the path the file would move to" do
      get reviews_path

      expect(response.body).to include("Les trois baudets", "Guess Who", "Emmanuel Guibert", "Not confirmed by a catalogue", "AI thinks so")
      expect(response.body).to include("Unknown/ariol.epub", ERB::Util.html_escape(BookLayout.relative_path(format: "epub", title: "Les trois baudets", author: "Emmanuel Guibert",
                                                                                                         series: "Ariol", series_position: "1")).split("/").last)
      expect(response.body).to include(%(aria-keyshortcuts="a"), %(aria-keyshortcuts="r"))
    end

    it "accepts: the values become the admin's, the file is written and organized" do
      expect { patch accept_review_path(book), as: :turbo_stream }
        .to have_enqueued_job(MetadataWriteBackJob).with(book).and have_enqueued_job(BookVerificationJob).with(book)

      book.reload
      expect(book).to have_attributes(title: "Les trois baudets", ai_suggestion: nil)
      expect(book.authors.map(&:name)).to eq([ "Emmanuel Guibert" ])
      expect(book.metadata_sources.values_at("title", "authors", "series")).to all(eq("user"))
      expect(book.locked_fields).to include("title", "authors", "series")
      expect(response.body).to include(%(action="remove"), "review_list")
    end

    it "rejects: the suggestion and the values the AI set alone go" do
      expect { patch reject_review_path(book) }.to have_enqueued_job(BookVerificationJob).with(book)

      expect(response).to redirect_to(reviews_path)
      book.reload
      expect(book).to have_attributes(ai_suggestion: nil, title: "ariol")
      expect(book.authors).to be_empty
      expect(book.metadata_sources).not_to have_key("authors")
      expect(book.book_changes.find_by(field: "authors")).to have_attributes(old_value: "Guess Who", new_value: nil, source: "user")
    end

    it "accepts the selected suggestions at once" do
      other = create(:book, library:, title: "x", ai_suggestion: { "title" => "Emma", "authors" => [ "Jane Austen" ] })

      patch accept_all_reviews_path, params: { book_ids: [ other.id ] }

      expect(response).to redirect_to(reviews_path)
      expect(other.reload).to have_attributes(title: "Emma", ai_suggestion: nil)
      expect(book.reload.ai_suggestion).to be_present
    end

    it "edits from the suggestion and answers the review on save" do
      get edit_book_path(book, suggestion: 1)
      expect(response.body).to include(%(value="Les trois baudets"), %(name="from_review"))

      patch book_path(book), params: { from_review: "1", book: { title: "Les Trois Baudets", series_name: "Ariol", series_position: "1",
                                                                  authors_attributes: { "0" => { name: "Emmanuel Guibert", role: "author" } } } }

      expect(response).to redirect_to(reviews_path)
      expect(book.reload).to have_attributes(title: "Les Trois Baudets", ai_suggestion: nil)
    end

    it "shows the empty state when nothing waits" do
      book.update!(ai_suggestion: nil)
      get reviews_path
      expect(response.body).to include("Nothing to review")
    end
  end
end
