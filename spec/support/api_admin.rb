# For rswag specs of /api/v1/admin: signs requests with `user`'s token, and documents and proves who is refused.
RSpec.shared_context "with an API token" do
  let(:user) { create(:user, :admin) }
  let(:token_and_plaintext) { ApiToken.generate(user: user, name: "spec") }
  let(:Authorization) { "Bearer #{token_and_plaintext.last}" } # rubocop:disable RSpec/VariableName
end

RSpec.shared_context "with refusals of non-admins" do
  response "401", "missing, unknown or revoked token, or disabled user" do
    schema "$ref" => "#/components/schemas/ApiError"
    before { token_and_plaintext.first.revoke! }

    run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("unauthorized") }
  end

  response "401", "token of a disabled admin", document: false do
    schema "$ref" => "#/components/schemas/ApiError"
    before do
      token_and_plaintext
      user.update_columns(disabled_at: Time.current)
    end

    run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("unauthorized") }
  end

  response "403", "the user is not an admin" do
    schema "$ref" => "#/components/schemas/ApiError"
    let(:user) { create(:user) }

    run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("forbidden") }
  end
end
