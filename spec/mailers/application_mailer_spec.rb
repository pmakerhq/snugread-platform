require "rails_helper"

RSpec.describe ApplicationMailer do
  let(:user) { create(:user) }
  let(:public_url) { Snugread::PublicUrl.from_env("SNUGREAD_URL" => "https://books.example.test") }

  around do |example|
    url_options = ActionMailer::Base.default_url_options
    example.run
  ensure
    ActionMailer::Base.default_url_options = url_options
    Snugread::PublicUrl.current = nil
  end

  it "links to the public address and sends from its domain" do
    Snugread::PublicUrl.current = public_url
    ActionMailer::Base.default_url_options = public_url.url_options

    mail = MagicLinkMailer.sign_in_link(user)

    expect(mail.text_part.body.to_s).to match(%r{https://books\.example\.test/magic_link/\S+})
    expect(mail[:from].to_s).to eq("SnugRead <noreply@books.example.test>")
  end

  it "prefers MAILER_FROM" do
    Snugread::PublicUrl.current = public_url
    stub_const("ENV", ENV.to_h.merge("MAILER_FROM" => "Library <library@example.org>"))
    expect(MagicLinkMailer.sign_in_link(user)[:from].to_s).to eq("Library <library@example.org>")
  end

  it "keeps the placeholder sender when nothing is configured" do
    expect(MagicLinkMailer.sign_in_link(user)[:from].to_s).to eq("SnugRead <noreply@example.com>")
  end
end
