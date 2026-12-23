require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers -- rswag response groups each need their own setup

RSpec.describe "API v1 admin users" do
  include_context "with an API token"

  let(:member) { create(:user, email_address: "member@example.com") }

  path "/api/v1/admin/users" do
    get "List users" do
      operationId "listUsers"
      tags "Administration: users"
      description "Ordered by email address."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of users" do
        schema "$ref" => "#/components/schemas/AdminUserList"
        before { member.disable! }

        run_test! do |response|
          expect(response.parsed_body["data"].map { _1.values_at("email_address", "role", "disabled") })
            .to eq([ [ "member@example.com", "member", true ], [ user.email_address, "admin", false ] ])
          expect(response.body).not_to include("password")
        end
      end

      include_context "with refusals of non-admins"

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test!
      end
    end

    post "Invite a user" do
      operationId "createUser"
      tags "Administration: users"
      description "Creates the account and returns the link where its owner chooses a password. Nothing is emailed."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/AdminUserCreate" }
      let(:payload) { { email_address: "New@Example.com", role: "member" } }

      response "201", "the user and the invitation link" do
        schema "$ref" => "#/components/schemas/AdminUserInvitation"

        run_test! do |response|
          created = User.find_by!(email_address: "new@example.com")
          expect(response.parsed_body["user"]).to include("id" => created.id, "role" => "member", "disabled" => false)
          expect(User.find_by_invitation_token(response.parsed_body["invitation_url"][%r{/invitations/(.+)\z}, 1])).to eq(created)
          expect(response.headers["Cache-Control"]).to include("no-store")
        end
      end

      include_context "with refusals of non-admins"

      response "422", "invalid or taken email address, or unknown role" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { email_address: "bad", role: "owner" } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to contain_exactly("email_address", "role")
        end
      end
    end
  end

  path "/api/v1/admin/users/{id}" do
    parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
    let(:id) { member.id }

    get "Read a user" do
      operationId "getUser"
      tags "Administration: users"
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the user" do
        schema "$ref" => "#/components/schemas/AdminUser"
        run_test! { |response| expect(response.parsed_body["email_address"]).to eq("member@example.com") }
      end

      include_context "with refusals of non-admins"

      response "404", "unknown user" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end

    patch "Change the role of a user" do
      operationId "updateUser"
      tags "Administration: users"
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/AdminUserUpdate" }
      let(:payload) { { role: "admin" } }

      response "200", "the updated user" do
        schema "$ref" => "#/components/schemas/AdminUser"
        run_test! { expect(member.reload).to be_admin }
      end

      response "200", "null and unknown fields change nothing", document: false do
        let(:payload) { { role: nil, email_address: "x@example.com", disabled_at: Time.current, password: "a new password" } }

        run_test! { expect(member.reload.attributes).to eq(User.find(member.id).attributes).and include("email_address" => "member@example.com", "role" => "member", "disabled_at" => nil) }
      end

      include_context "with refusals of non-admins"

      response "404", "unknown user" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "unknown role, or the last active admin" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { user.id }
        let(:payload) { { role: "member" } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details")).to eq("base" => [ "There must be at least one active admin" ])
          expect(user.reload).to be_admin
        end
      end
    end
  end

  path "/api/v1/admin/users/{user_id}/disablement" do
    parameter name: :user_id, in: :path, schema: { type: :integer, format: :int64 }
    let(:user_id) { member.id }

    post "Disable a user" do
      operationId "disableUser"
      tags "Administration: users"
      description "Signs the user out everywhere. Their tokens answer 401 until the account is enabled again."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the disabled user" do
        schema "$ref" => "#/components/schemas/AdminUser"
        before { create(:session, user: member) }

        run_test! do |response|
          expect(response.parsed_body["disabled"]).to be(true)
          expect(member.reload).to be_disabled
          expect(member.sessions).to be_empty
        end
      end

      include_context "with refusals of non-admins"

      response "404", "unknown user" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:user_id) { 0 }

        run_test!
      end

      response "422", "your own account, or the last active admin" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:user_id) { user.id }
        before { create(:user, :admin) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details")).to eq("base" => [ "You cannot disable your own account" ])
          expect(user.reload).to be_active
        end
      end
    end

    delete "Enable a disabled user" do
      operationId "enableUser"
      tags "Administration: users"
      produces "application/json"
      security [ { bearer: [] } ]
      before { member.disable! }

      response "200", "the enabled user" do
        schema "$ref" => "#/components/schemas/AdminUser"
        run_test! do |response|
          expect(response.parsed_body["disabled"]).to be(false)
          expect(member.reload).to be_active
        end
      end

      include_context "with refusals of non-admins"

      response "404", "unknown user" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:user_id) { 0 }

        run_test!
      end
    end
  end

  path "/api/v1/admin/users/{user_id}/invitation" do
    parameter name: :user_id, in: :path, schema: { type: :integer, format: :int64 }
    let(:user_id) { member.id }

    post "Email the invitation of a user" do
      operationId "sendUserInvitation"
      tags "Administration: users"
      description "Emails a new link where the user chooses a password, valid 7 days."
      produces "application/json"
      security [ { bearer: [] } ]

      response "202", "the email is on its way" do
        run_test! { expect(ActionMailer::MailDeliveryJob).to have_been_enqueued.with("InvitationMailer", "invite", "deliver_now", args: [ member ]) }
      end

      include_context "with refusals of non-admins"

      response "404", "unknown or disabled user (`not_found`), or a server that does not send email (`mail_unavailable`)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { member.disable! }

        run_test! { expect(ActionMailer::MailDeliveryJob).not_to have_been_enqueued }
      end

      response "404", "no mail server", document: false do
        before { allow(Snugread).to receive(:mail_configured?).and_return(false) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("mail_unavailable") }
      end
    end
  end

  path "/api/v1/admin/users/{user_id}/invitation_link" do
    parameter name: :user_id, in: :path, schema: { type: :integer, format: :int64 }
    let(:member) { User.invite(email_address: "member@example.com", role: "member") }
    let(:user_id) { member.id }

    post "Create a new invitation link" do
      operationId "createUserInvitationLink"
      tags "Administration: users"
      description "For an invited user whose link expired or was lost. Only until they first sign in. Nothing is emailed."
      produces "application/json"
      security [ { bearer: [] } ]

      response "201", "the user and the new link" do
        schema "$ref" => "#/components/schemas/AdminUserInvitation"
        before { travel_to(8.days.ago) { member } }

        run_test! do |response|
          expect(User.find_by_invitation_token(response.parsed_body["invitation_url"][%r{/invitations/(.+)\z}, 1])).to eq(member)
          expect(response.headers["Cache-Control"]).to include("no-store")
        end
      end

      include_context "with refusals of non-admins"

      response "404", "unknown or disabled user" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { member.disable! }

        run_test!
      end

      response "409", "the user already signed in (`already_joined`): the link would let an admin choose their password" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { create(:session, user: member) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("already_joined")
          expect(response.body).not_to include("/invitations/")
        end
      end

      it "refuses whatever trace of a sign-in is left", :aggregate_failures do
        [ -> { _1.update!(onboarded_at: Time.current) }, -> { _1.update!(magic_link_consumed_at: Time.current) },
          -> { ApiToken.generate(user: _1, name: "old").first.revoke! } ].each_with_index do |trace, index|
          joined = User.invite(email_address: "joined#{index}@example.com", role: "member").tap(&trace)
          post "/api/v1/admin/users/#{joined.id}/invitation_link", headers: { "Authorization" => self.Authorization }
          expect(response).to have_http_status(:conflict)
        end
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers
