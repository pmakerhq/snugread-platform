require "rails_helper"

RSpec.describe "Admin library rescans", :library_roots do
  let!(:library) { create(:library) }

  before { clear_enqueued_jobs }

  it "lets an admin enqueue a scan" do
    sign_in_as(create(:user, :admin))
    expect { post admin_library_rescan_path(library) }.to have_enqueued_job(LibraryScanJob).with(library)
    expect(response).to redirect_to(admin_library_path(library))
    expect(flash[:notice]).to eq(I18n.t("admin.libraries.rescans.create.queued"))
  end

  it "hides the route from members" do
    sign_in_as(create(:user))
    expect { post admin_library_rescan_path(library) }.not_to have_enqueued_job(LibraryScanJob)
    expect(response).to have_http_status(:not_found)
  end
end
