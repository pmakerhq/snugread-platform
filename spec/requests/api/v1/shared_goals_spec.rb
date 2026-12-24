require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 shared goals", :library_roots do
  let(:user) { create(:user, name: "Ana") }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:camille) { create(:user, name: "Camille") }
  let(:book) { novel(create(:library)) }
  let(:stop) { section(book, "two").end_fraction.floor(4) }
  let(:goal) { SharedGoal.start!(user: camille, book:, percentage: stop) }

  path "/api/v1/books/{book_id}/stopping_points" do
    get "List where readers can agree to stop" do
      operationId "listStoppingPoints"
      tags "Reading together"
      description "The ends of the chapters, or shares of a book without chapters. The end of the book is always there."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :book_id, in: :path, type: :integer
      let(:book_id) { book.id }

      response "200", "the stopping points" do
        schema "$ref" => "#/components/schemas/StoppingPointList"

        run_test! do |response|
          expect(response.parsed_body["data"].pluck("title")).to eq([ "Chapter one", "Chapter two", nil ])
          expect(response.parsed_body["page_count"]).to be_nil
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { 0 }

        run_test!
      end
    end
  end

  path "/api/v1/shared_goals" do
    get "List the stopping points readers suggest" do
      operationId "listSharedGoals"
      tags "Reading together"
      description "Those the user joined, declined or was not asked about yet. Members and whether each got there are given to members only, and never where anyone is."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :book_id, in: :query, type: :integer, required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:book_id) { nil }
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "the stopping points" do
        schema "$ref" => "#/components/schemas/SharedGoalList"
        before do
          goal.join!(user)
          read_to(camille, book, "three")
        end

        run_test! do |response|
          body = response.parsed_body["data"].sole
          expect(body).to include("id" => goal.id, "status" => "joined", "mine" => false, "title" => nil, "started_by" => "Camille", "percentage" => stop)
          expect(body["members"].map { _1.except("user_id") }).to eq([ { "name" => "Camille", "me" => false, "reached" => true }, { "name" => "Ana", "me" => true, "reached" => false } ])
          expect(response.headers["Cache-Control"]).to include("no-store")
        end
      end

      response "200", "an invitation tells neither who joined nor who got there", document: false do
        schema "$ref" => "#/components/schemas/SharedGoalList"
        before do
          goal.join!(create(:user, name: "Noor"))
          read_to(camille, book, "three")
        end

        run_test! do |response|
          expect(response.parsed_body["data"].sole).to include("status" => "invited", "members" => [], "title" => nil)
          expect(response.body).not_to include("Noor")
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end

    post "Suggest a stopping point" do
      operationId "createSharedGoal"
      tags "Reading together"
      description "The other readers see the name of the user, the book and the place, and can join. One per user and book: a new one ends the previous one, " \
                  "and everyone joins again. A stopping point never moves."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/SharedGoalCreate" }
      let(:payload) { { book_id: book.id, percentage: stop } }

      response "201", "suggested" do
        schema "$ref" => "#/components/schemas/SharedGoal"

        run_test! { |response| expect(response.parsed_body).to include("mine" => true, "status" => "joined", "title" => "Chapter two") }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { book_id: 0, percentage: stop } }

        run_test!
      end

      response "422", "a place outside the book, or a user without a name" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { book_id: book.id, percentage: 1.5 } }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "percentage" ]) }
      end

      response "422", "without a name", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:user) { create(:user) }

        run_test! { expect(SharedGoal.count).to eq(0) }
      end
    end
  end

  path "/api/v1/shared_goals/{id}" do
    delete "End a stopping point the user started" do
      operationId "deleteSharedGoal"
      tags "Reading together"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, type: :integer
      let(:id) { SharedGoal.start!(user:, book:, percentage: stop).id }

      response "204", "ended" do
        run_test! { expect(SharedGoal.count).to eq(0) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown, or started by someone else" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { goal.id }

        run_test! { expect(SharedGoal.exists?(goal.id)).to be(true) }
      end
    end
  end

  path "/api/v1/shared_goals/{shared_goal_id}/membership" do
    put "Join a stopping point" do
      operationId "joinSharedGoal"
      tags "Reading together"
      description "The other members then see the name of the user, and whether they got there. What was read before counts."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :shared_goal_id, in: :path, type: :integer
      let(:shared_goal_id) { goal.id }

      response "200", "joined" do
        schema "$ref" => "#/components/schemas/SharedGoal"

        run_test! { |response| expect(response.parsed_body["members"].pluck("name")).to eq(%w[ Camille Ana ]) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown, ended, or the user was removed from it" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { goal.members.create!(user:, status: :removed) }

        run_test!
      end

      response "422", "the user has no name" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:user) { create(:user) }

        run_test!
      end
    end

    delete "Leave a stopping point, or decline it" do
      operationId "leaveSharedGoal"
      tags "Reading together"
      description "Nobody is told about a refusal. A stopping point the user started ends."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :shared_goal_id, in: :path, type: :integer
      let(:shared_goal_id) { goal.id }

      response "204", "left" do
        before { goal.join!(user) }

        run_test! { expect(goal.reload.joined_members.map(&:user)).to eq([ camille ]) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:shared_goal_id) { 0 }

        run_test!
      end
    end
  end

  path "/api/v1/shared_goals/{shared_goal_id}/members/{user_id}" do
    delete "Remove someone from a stopping point the user started" do
      operationId "removeSharedGoalMember"
      tags "Reading together"
      description "They no longer see it, nor the one that replaces it."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :shared_goal_id, in: :path, type: :integer
      parameter name: :user_id, in: :path, type: :integer
      let(:mine) { SharedGoal.start!(user:, book:, percentage: stop).tap { _1.join!(camille) } }
      let(:shared_goal_id) { mine.id }
      let(:user_id) { camille.id }

      response "204", "removed" do
        run_test! { expect(SharedGoal.visible_to(camille)).to be_empty }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown, or started by someone else" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:shared_goal_id) { goal.id }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
