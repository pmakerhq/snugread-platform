require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 tonight", :library_roots do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:library) { create(:library) }
  let!(:story) { create(:book, library:, title: "The Yellow Wallpaper", status: "ready", word_count: 5_000, created_at: 2.days.ago) }
  let!(:novel) { create(:book, library:, title: "Emma", status: "ready", word_count: 160_000, created_at: 3.days.ago) }

  path "/api/v1/tonight" do
    get "One book for tonight" do
      operationId "getTonight"
      tags "Tonight"
      description "One book with the reason it is suggested: a current one, the next volume of a series, one the user planned, else a new one."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the suggestion" do
        schema "$ref" => "#/components/schemas/Tonight"
        before { create(:reading_progress, user:, book: novel, percentage: 0.4) }

        run_test! do |response|
          body = response.parsed_body
          expect(body["suggestion"]).to include("book" => a_hash_including("id" => novel.id),
            "reason" => { "code" => "reading", "text" => "You're 40% in. You last read it less than a minute ago." })
          expect(body["refused"]).to be(false)
        end
      end

      response "200", "nothing to suggest", document: false do
        schema "$ref" => "#/components/schemas/Tonight"
        before { Book.update_all(status: "missing") }

        run_test! { |response| expect(response.parsed_body).to eq("suggestion" => nil, "refused" => false) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end
  end

  path "/api/v1/tonight/fits" do
    get "What fits in the time the user has" do
      operationId "listTonightFits"
      tags "Tonight"
      description "At most #{Tonight::Fits::SIZE} answers: where the current books can stop, then whole short books and comics. The times follow the pace of the user."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :minutes, in: :query, required: true, schema: { type: :integer, minimum: 5, maximum: 240 }, description: "The web offers #{Tonight::Fits::CHOICES.to_sentence}"
      let(:minutes) { 25 }

      response "200", "the answers" do
        schema "$ref" => "#/components/schemas/TonightFits"

        run_test! do |response|
          expect(response.parsed_body["data"]).to contain_exactly(
            a_hash_including("book" => a_hash_including("id" => story.id), "kind" => "book", "text" => "The whole book", "minutes" => 20, "measured" => false))
        end
      end

      response "400", "missing time" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:minutes) { nil }

        run_test!
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "invalid time" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:minutes) { 100_000 }

        run_test!
      end

      response "422", "a time that is not a number", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:minutes) { "25abc" }

        run_test!
      end
    end
  end

  path "/api/v1/tonight/refusals" do
    post "Not this book tonight" do
      operationId "refuseTonightBook"
      tags "Tonight"
      description "The book is not suggested again today, on any device of the user. Answers with the next suggestion."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/TonightRefusal" }
      let(:payload) { { book_id: story.id, time_zone: "Europe/Paris" } }

      response "200", "the next suggestion" do
        schema "$ref" => "#/components/schemas/Tonight"

        run_test! do |response|
          expect(response.parsed_body.dig("suggestion", "book", "id")).to eq(novel.id)
          expect(response.parsed_body["refused"]).to be(true)
          expect(TonightRefusal.pluck(:user_id, :book_id)).to eq([ [ user.id, story.id ] ])
        end
      end

      response "200", "without a time zone", document: false do
        schema "$ref" => "#/components/schemas/Tonight"
        let(:payload) { { book_id: story.id, time_zone: nil } }

        run_test! { expect(TonightRefusal.sole.expires_at).to be_within(1.minute).of(24.hours.from_now) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown or removed book" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { story.update_columns(removed_at: Time.current) }

        run_test!
      end

      response "422", "unknown time zone" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { book_id: story.id, time_zone: "../../etc/passwd" } }

        run_test!
      end
    end

    delete "Bring back the books refused today" do
      operationId "bringBackTonightBooks"
      tags "Tonight"
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the suggestion" do
        schema "$ref" => "#/components/schemas/Tonight"
        let!(:other) { create(:tonight_refusal, book: story) }
        before { TonightRefusal.refuse!(user:, book: story) }

        run_test! do |response|
          expect(response.parsed_body.dig("suggestion", "book", "id")).to eq(story.id)
          expect(TonightRefusal.all).to contain_exactly(other)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
