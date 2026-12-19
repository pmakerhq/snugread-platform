require "rails_helper"

RSpec.describe "Admin user disablements" do
  let!(:admin) { create(:user, :admin) }
  let!(:member) { create(:user) }

  before { sign_in_as(admin) }

  it "disables a user and destroys their sessions" do
    create(:session, user: member)
    post admin_user_disablement_path(member)
    expect(response).to redirect_to(admin_users_path)
    expect(member.reload).to be_disabled
    expect(member.sessions).to be_empty
  end

  it "re-enables a user" do
    member.update!(disabled_at: Time.current)
    delete admin_user_disablement_path(member)
    expect(member.reload).to be_active
  end

  it "cannot disable self" do
    create(:user, :admin)
    post admin_user_disablement_path(admin)
    expect(admin.reload).to be_active
    expect(flash[:alert]).to eq(I18n.t("admin.users.disablements.create.self"))
  end

  it "cannot disable the last active admin" do
    other = create(:user, :admin)
    admin.update_columns(disabled_at: nil)
    sign_in_as(other)
    other.update_columns(role: "member")
    post admin_user_disablement_path(admin)
    expect(response).to have_http_status(:not_found)
  end
end
