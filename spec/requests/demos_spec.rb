require "rails_helper"

RSpec.describe "Demo" do
  before { create(:user, :admin) }

  it "is absent from other instances", :aggregate_failures do
    get new_session_path
    expect(response.body).not_to include(demo_path)
    expect { post demo_path }.not_to change(User, :count)
    expect(response).to have_http_status(:not_found)
  end

  it "has no open door for files" do
    post "/rails/active_storage/direct_uploads", params: { blob: { filename: "a", byte_size: 1, checksum: "a" } }, as: :json
    expect(response).to have_http_status(:not_found)
  end

  context "when it is on" do
    before { allow(Demo).to receive(:enabled?).and_return(true) }

    it "signs each visitor in to an account of their own", :aggregate_failures do
      get new_session_path
      expect(response.body).to include(I18n.t("sessions.new.demo"))

      expect { post demo_path }.to change(User.where.not(expires_at: nil), :count).by(1)
      follow_redirect!
      expect(response).to have_http_status(:ok)
      reset!
      expect { post demo_path }.to change(User, :count).by(1)
    end

    it "sends a visitor whose account was deleted back to the sign-in page" do
      post demo_path
      travel 25.hours
      Demo.purge!
      get root_path
      expect(response).to redirect_to(new_session_path)
    end

    it "refuses the files of visitors, in one piece or in chunks", :aggregate_failures do
      library = create(:library, :managed)
      post demo_path
      get new_library_upload_path(library)
      expect(response).to have_http_status(:forbidden)
      post "/uploads", headers: { "Tus-Resumable" => "1.0.0", "Upload-Length" => "10" }
      expect(response).to have_http_status(:unauthorized)
    end

    it "says when it is full", :aggregate_failures do
      stub_const("Demo::MAX_ACCOUNTS", 0)
      post demo_path
      expect(flash[:alert]).to eq(I18n.t("sessions.demo_full"))
    end

    it "limits the accounts of an address, with those of the API", :aggregate_failures do
      5.times { post demo_path }
      5.times { post "/api/v1/demo_session", params: { name: "Pixel 10" }, as: :json }
      expect { post demo_path }.not_to change(User, :count)
      expect(flash[:alert]).to eq(I18n.t("sessions.rate_limited"))
    end
  end
end
