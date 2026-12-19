require "rails_helper"

RSpec.describe Api::V1::BaseController, type: :controller do
  controller do
    def index
      ids = paginate(User.order(:id)).map(&:id)
      render json: { data: ids, meta: { next_cursor: @pagy.next, per_page: @pagy.limit } } # rubocop:disable RSpec/InstanceVariable
    end

    def missing = params.expect(thing: :x)
    def gone = User.find(0)
    def invalid = User.create!(email_address: "bad")
    def nope = forbidden("Not yours")
  end

  let(:user) { create(:user) }

  before do
    routes.draw do
      get "index" => "api/v1/base#index"
      get "missing" => "api/v1/base#missing"
      get "gone" => "api/v1/base#gone"
      get "invalid" => "api/v1/base#invalid"
      get "nope" => "api/v1/base#nope"
    end
    request.headers["Authorization"] = "Bearer #{ApiToken.generate(user: user, name: "spec").last}"
  end

  it "paginates with opaque keyset cursors, null on the last page" do
    create_list(:user, 4)
    get :index, params: { per_page: 2 }
    first = response.parsed_body
    expect(first["data"].size).to eq(2)
    expect(first["meta"]).to include("per_page" => 2)
    get :index, params: { per_page: 2, cursor: first["meta"]["next_cursor"] }
    second = response.parsed_body
    get :index, params: { per_page: 2, cursor: second["meta"]["next_cursor"] }
    last = response.parsed_body
    expect(first["data"] + second["data"] + last["data"]).to eq(User.order(:id).ids)
    expect(last["meta"]["next_cursor"]).to be_nil
  end

  it "defaults to 100 per page and caps at 500" do
    get :index
    expect(response.parsed_body["meta"]["per_page"]).to eq(100)
    get :index, params: { per_page: 9999 }
    expect(response.parsed_body["meta"]["per_page"]).to eq(500)
  end

  it "answers 422 on an invalid cursor" do
    get :index, params: { cursor: "garbage" }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]["code"]).to eq("invalid_cursor")
  end

  it "maps exceptions to the error format" do
    get :missing
    expect(response).to have_http_status(:bad_request)
    get :gone
    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body["error"]["message"]).to eq("User not found")
    get :invalid
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]["details"]).to include("email_address")
    get :nope
    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body["error"]["code"]).to eq("forbidden")
  end
end
