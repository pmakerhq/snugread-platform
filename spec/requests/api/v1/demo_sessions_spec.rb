require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup -- rswag response groups each need their own setup

RSpec.describe "API v1 demo session" do
  let(:payload) { { name: "Pixel 10" } }

  before do
    create(:user, :admin)
    allow(Demo).to receive(:enabled?).and_return(true)
  end

  path "/api/v1/demo_session" do
    post "Open a temporary account on a demo server" do
      operationId "createDemoSession"
      tags "Session"
      description "Creates a member account and its token, without signing up. Both are deleted a day later. Only on a demo server. " \
                  "Limited to 10 accounts per hour and IP address, shared with the web page."
      consumes "application/json"
      produces "application/json"
      security []
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/DemoSessionCreate" }

      response "201", "the new account and its token" do
        schema "$ref" => "#/components/schemas/DemoSession"

        run_test! do |response|
          user = ApiToken.authenticate(response.parsed_body["token"]).user
          expect(user).to be_member
          expect(response.parsed_body).to include("name" => "Pixel 10", "email_address" => user.email_address, "expires_at" => user.expires_at.as_json)
          expect(response.headers["Cache-Control"]).to eq("no-store")
        end
      end

      response "400", "missing name" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { {} }

        run_test! { expect(User.count).to eq(1) }
      end

      response "404", "not a demo server (`demo_unavailable`)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Demo).to receive(:enabled?).and_return(false) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("demo_unavailable")
          expect(User.count).to eq(1)
        end
      end

      response "409", "the server has no account yet (`setup_required`): finish the setup in a browser" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { User.delete_all }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("setup_required") }
      end

      response "422", "invalid token name" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: "x" * 101 } }

        run_test! { expect(User.count).to eq(1) }
      end

      response "503", "too many visitors at the moment (`demo_full`)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { stub_const("Demo::MAX_ACCOUNTS", 0) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("demo_full") }
      end

      response "429", "too many accounts" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { 10.times { post "/api/v1/demo_session", params: { name: "x" }, as: :json } }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup
