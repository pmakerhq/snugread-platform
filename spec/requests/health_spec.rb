require "rails_helper"

RSpec.describe "Health check", type: :request do
  it "responds 200 on /up" do
    get rails_health_check_path

    expect(response).to have_http_status(:ok)
  end
end
