require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 reviews", :backup_root, :library_roots do
  let(:user) { create(:user, :admin) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:library) { create(:library) }
  let(:external) { create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s) }
  let!(:book) do
    create(:book, library: library, relative_path: "Unknown/ariol.epub", title: "ariol", status: "ready", metadata_sources: { "title" => "path", "authors" => "ai" },
                  ai_suggestion: { "title" => "Les trois baudets", "authors" => [ "Emmanuel Guibert" ], "series" => "Ariol", "series_position" => "1", "confidence" => "medium" })
  end
  let(:id) { book.id }

  before { book.book_authors.create!(author: Author.for_name("Guess Who"), position: 0) }

  path "/api/v1/reviews" do
    get "List suggestions to review" do
      operationId "listReviews"
      tags "Reviews"
      description "Admins only. AI suggestions no catalogue confirmed, beside the current metadata of their book."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"

      response "200", "a page of suggestions" do
        schema "$ref" => "#/components/schemas/ReviewList"
        before { create(:book, library: library, status: "ready") }

        run_test! do |response|
          review = response.parsed_body["data"].sole
          expect(review).to include("id" => id, "relative_path" => "Unknown/ariol.epub", "writable" => true)
          expect(review["new_path"]).to include("Les trois baudets")
          expect(review["book"]).to include("title" => "ariol")
          expect(review["suggestion"]).to eq("title" => "Les trois baudets", "authors" => [ "Emmanuel Guibert" ], "series" => "Ariol", "series_position" => 1.0, "language" => nil,
                                             "isbn" => nil, "publisher" => nil, "confidence" => "medium", "confirmed_by" => nil)
        end
      end

      it "runs the same number of queries whatever the number of suggestions" do
        count = lambda do
          queries = []
          callback = ->(*, payload) { queries << payload[:sql] unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) }
          ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get "/api/v1/reviews", headers: { "Authorization" => self.Authorization } }
          expect(response).to have_http_status(:ok)
          queries.size
        end
        count.call
        few = count.call
        %w[ Ann Bob Cid ].each do |name|
          create(:book, library: library, relative_path: "Unknown/#{name}.epub", status: "ready", ai_suggestion: book.ai_suggestion.except("authors"))
            .book_authors.create!(author: Author.for_name(name), position: 0)
        end

        expect(count.call).to eq(few)
        expect(response.parsed_body["data"].size).to eq(4)
      end

      it_behaves_like "an admin operation"

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor") }
      end
    end
  end

  path "/api/v1/reviews/{id}/accept" do
    patch "Accept a suggestion" do
      operationId "acceptReview"
      tags "Reviews"
      description "Admins only. The values become an edit by the admin: locked, written into the file, and the file is organized."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "200", "the updated book" do
        schema "$ref" => "#/components/schemas/Book"

        run_test! do |response|
          expect(response.parsed_body).to include("title" => "Les trois baudets", "locked_fields" => include("title", "authors", "series"))
          expect(response.parsed_body["authors"].pluck("name")).to eq([ "Emmanuel Guibert" ])
          expect(book.reload.ai_suggestion).to be_nil
        end
      end

      it_behaves_like "an admin operation"

      response "404", "no suggestion waits for this book" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { book.update!(ai_suggestion: nil) }

        run_test!
      end

      response "422", "the values cannot be saved; edit the book instead" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { book.update!(ai_suggestion: { "title" => "Ariol", "language" => "klingon", "confidence" => "low" }) }

        run_test! do
          expect(book.reload.title).to eq("ariol")
          expect(book.ai_suggestion).to be_present
        end
      end
    end
  end

  path "/api/v1/reviews/{id}/reject" do
    patch "Reject a suggestion" do
      operationId "rejectReview"
      tags "Reviews"
      description "Admins only. Values the AI had already set on its own are cleared too; the title goes back to the file name."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "200", "the book" do
        schema "$ref" => "#/components/schemas/Book"

        run_test! do |response|
          expect(response.parsed_body).to include("title" => "ariol", "authors" => [])
          expect(book.reload.ai_suggestion).to be_nil
        end
      end

      it_behaves_like "an admin operation"

      response "404", "no suggestion waits for this book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end
  end

  path "/api/v1/reviews/accept_all" do
    patch "Accept several suggestions" do
      operationId "acceptAllReviews"
      tags "Reviews"
      description "Admins only. Only the listed books, 100 at most: send those the user has seen. Books without a suggestion are ignored."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/ReviewAcceptAll" }
      let(:refused) { create(:book, library: library, title: "x", status: "ready", ai_suggestion: { "title" => "X", "language" => "klingon", "confidence" => "low" }) }
      let!(:unseen) { create(:book, library: library, title: "y", status: "ready", ai_suggestion: { "title" => "Y", "confidence" => "low" }) }
      let(:payload) { { book_ids: [ id, refused.id, 0 ] } }

      response "200", "what was accepted and what was refused" do
        schema "$ref" => "#/components/schemas/ReviewAcceptAllResult"

        run_test! do |response|
          expect(response.parsed_body).to eq("accepted_book_ids" => [ id ], "refused_book_ids" => [ refused.id ])
          expect(book.reload.title).to eq("Les trois baudets")
          expect(unseen.reload.ai_suggestion).to be_present
        end
      end

      it_behaves_like "an admin operation"

      response "400", "no book_ids" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { {} }

        run_test!
      end

      response "422", "more than 100 books" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { book_ids: (1..101).to_a } }

        run_test! { expect(book.reload.ai_suggestion).to be_present }
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
