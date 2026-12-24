require "rails_helper"

RSpec.describe "PWA" do
  it "serves the manifest without signing in" do
    get pwa_manifest_path(format: :json)

    manifest = response.parsed_body
    expect(response).to have_http_status(:ok)
    expect(manifest).to include("name" => "SnugRead", "start_url" => "/", "display" => "standalone", "scope" => "/")
    expect(manifest["theme_color"]).to match(/\A#\h{6}\z/)
  end

  it "declares 192 and 512 icons, including a maskable one" do
    get pwa_manifest_path(format: :json)

    icons = response.parsed_body["icons"]
    expect(icons).to include(a_hash_including("sizes" => "192x192", "purpose" => "any"),
                             a_hash_including("sizes" => "512x512", "purpose" => "any"),
                             a_hash_including("sizes" => "512x512", "purpose" => "maskable"))
  end

  it "ships every icon referenced by the manifest" do
    get pwa_manifest_path(format: :json)

    response.parsed_body["icons"].each do |icon|
      expect(Rails.public_path.join(icon["src"].delete_prefix("/"))).to exist
    end
  end

  it "serves the service worker as JavaScript without signing in" do
    get "/service-worker.js"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/javascript")
    expect(response.body).to match(%r{importScripts\("/assets/service_worker-\h+\.js"\)})
  end

  it "links the manifest and theme tags from the layout" do
    create(:user)
    get new_session_path

    expect(response.body).to include('rel="manifest"', 'name="theme-color"', 'rel="apple-touch-icon"')
  end

  it "ships the offline page" do
    expect(Rails.public_path.join("offline.html")).to exist
  end
end
