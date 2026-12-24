require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName -- run_test! defines the examples, each with its own setup

RSpec.describe "API v1 KOReader sync" do
  let(:user) { create(:user) }
  let(:Authorization) { "Bearer #{ApiToken.generate(user: user, name: "spec").last}" }

  path "/api/v1/koreader" do
    get "KOReader sync of the current user" do
      operationId "getKoreaderSync"
      tags "KOReader"
      description "What to type in KOReader, whose stock progress sync plugin talks to `server_address`, and the last time a device did. " \
                  "Positions sent by KOReader for a book of the library are ordinary progress: see `listProgresses`."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the state of the sync" do
        schema "$ref" => "#/components/schemas/KoreaderSync"

        run_test! do |response|
          expect(response.parsed_body).to eq("enabled" => false, "server_address" => "http://www.example.com/koreader", "username" => user.email_address,
            "password_created_at" => nil, "last_used_at" => nil, "last_device" => nil)
        end
      end

      response "200", "a device already synced", document: false do
        schema "$ref" => "#/components/schemas/KoreaderSync"
        before do
          KoreaderCredential.generate(user)
          user.koreader_credential.touch_last_used
          create(:koreader_position, user:, device: "Kitchen")
          create(:koreader_position, device: "Someone else's")
        end

        run_test! { |response| expect(response.parsed_body).to include("enabled" => true, "last_device" => "Kitchen", "last_used_at" => be_present) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end

    post "Create the KOReader password" do
      operationId "createKoreaderPassword"
      tags "KOReader"
      description "Turns the sync on. The generated password is in this answer only, and replaces the previous one: devices have to sign in again. It opens nothing but the sync."
      produces "application/json"
      security [ { bearer: [] } ]

      response "201", "the password, and the state of the sync" do
        schema "$ref" => "#/components/schemas/KoreaderPassword"

        run_test! do |response|
          expect(response.headers["Cache-Control"]).to include("no-store")
          key = OpenSSL::Digest::MD5.hexdigest(response.parsed_body["password"])
          expect(KoreaderCredential.authenticate(user.email_address, key).user).to eq(user)
          expect(response.parsed_body).to include("enabled" => true, "password_created_at" => be_present)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end

    delete "Turn KOReader sync off" do
      operationId "deleteKoreaderPassword"
      tags "KOReader"
      description "Revokes the password. The reading positions stay."
      produces "application/json"
      security [ { bearer: [] } ]

      response "204", "off, or already off" do
        before { [ user, create(:user) ].each { KoreaderCredential.generate(it) } }

        run_test! { expect(KoreaderCredential.pluck(:user_id)).to eq([ User.where.not(id: user.id).pick(:id) ]) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName
