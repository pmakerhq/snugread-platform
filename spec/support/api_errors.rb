# The answers every admin operation of the API documents: a missing token, and a member's token.
RSpec.shared_examples "an admin operation" do # rubocop:disable RSpec/SharedContext -- run_test! defines the examples
  response "401", "missing or invalid token" do
    schema "$ref" => "#/components/schemas/ApiError"
    let(:Authorization) { "Bearer nope" } # rubocop:disable RSpec/VariableName

    run_test!
  end

  response "403", "not an admin" do
    schema "$ref" => "#/components/schemas/ApiError"
    let(:user) { create(:user) }

    run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("forbidden") }
  end
end
