require "rails_helper"

RSpec.describe "API v1 errors" do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }

  it "answers an unknown route with a JSON 404" do
    get "/api/v1/nope/at/all"
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body).to eq("error" => { "code" => "not_found", "message" => "Route not found" })
  end

  it "answers 400 in the error format on a malformed JSON body" do
    post "/api/v1/nope", params: "{oops", headers: { "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body["error"]["code"]).to eq("bad_request")
  end

  it "answers 429 in the error format after 300 requests per minute, per token" do
    300.times { get "/api/v1/me", headers: headers }
    expect(response).to have_http_status(:ok)
    get "/api/v1/me", headers: headers
    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body).to eq("error" => { "code" => "rate_limited", "message" => "Too many requests" })
    get "/api/v1/me", headers: { "Authorization" => "Bearer #{ApiToken.generate(user: user, name: "other").last}" }
    expect(response).to have_http_status(:ok)
  end

  it "limits unauthenticated attempts per IP" do
    300.times { get "/api/v1/me" }
    get "/api/v1/me"
    expect(response).to have_http_status(:too_many_requests)
  end
end
