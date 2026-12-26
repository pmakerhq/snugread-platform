require "rails_helper"

RSpec.describe Demo do
  it "is off unless asked for" do
    expect(described_class).not_to be_enabled
  end

  it "opens a member account that lasts a day" do
    freeze_time do
      expect(described_class.start!).to have_attributes(role: "member", onboarded?: true, expires_at: 24.hours.from_now)
    end
  end

  it "deletes the accounts that are due with all they hold, and no other", :aggregate_failures do
    regular = create(:user)
    due = described_class.start!
    book = create(:book)
    %i[ annotation bookmark reading_progress ].each { create(_1, user: due, book: book) }
    %i[ collection reading_list api_token ].each { create(_1, user: due) }
    due.sessions.create!
    travel 23.hours
    recent = described_class.start!
    travel 2.hours

    described_class.purge!

    expect(User.all).to contain_exactly(regular, recent)
    expect([ Annotation, Bookmark, ReadingProgress, Collection, ReadingList, ApiToken, Session ].sum(&:count)).to eq(0)
    expect(Book.exists?(book.id)).to be(true)
  end

  it "goes on when an account cannot be deleted" do
    stuck, due = Array.new(2) { described_class.start! }
    allow(User).to receive(:where).and_call_original
    allow(User).to receive(:where).with(expires_at: anything).and_return(User.where(id: [ stuck.id, due.id ]).tap { |users| allow(users).to receive(:find_each).and_yield(stuck).and_yield(due) })
    allow(stuck).to receive(:destroy!).and_raise(ActiveRecord::InvalidForeignKey)

    described_class.purge!

    expect(User.all).to contain_exactly(stuck)
  end

  it "ends the access of an account on time, before it is deleted", :aggregate_failures do
    user = described_class.start!
    _, plaintext = ApiToken.generate(user: user, name: "spec")
    expect(ApiToken.authenticate(plaintext)).to be_present
    travel 24.hours + 1.second
    expect(ApiToken.authenticate(plaintext)).to be_nil
    expect(user.reload).not_to be_active
  end

  it "keeps a visitor who was made an admin" do
    user = described_class.start!
    user.update!(role: :admin)
    expect(user.reload.expires_at).to be_nil
  end

  it "has room for so many accounts" do
    stub_const("Demo::MAX_ACCOUNTS", 1)
    create(:user)
    described_class.start!
    expect { described_class.start! }.to raise_error(Demo::Full)
  end

  it "takes an IPv6 network for one visitor", :aggregate_failures do
    expect(described_class.visitor("2001:db8:1:2:3::4")).to eq(described_class.visitor("2001:db8:1:2:ffff::1"))
    expect(described_class.visitor("2001:db8:1:3::4")).not_to eq(described_class.visitor("2001:db8:1:2::4"))
    expect(described_class.visitor("192.0.2.1")).to eq("192.0.2.1")
  end

  context "when it is on" do
    before { allow(described_class).to receive(:enabled?).and_return(true) }

    it "lets nobody share", :aggregate_failures do
      user = create(:user, name: "Ada")
      annotation = create(:annotation, user: user, note: "A note")
      expect(annotation.update(shared: true)).to be(false)
      expect(annotation.errors).to be_added(:shared, :demo)
      expect(SharedGoal.new(user: user, book: annotation.book, percentage: 0.5)).not_to be_valid
      expect(ReadingTogether).not_to be_available
    end

    it "shows nothing that was shared before", :aggregate_failures do
      allow(described_class).to receive(:enabled?).and_return(false)
      author = create(:user, name: "Ada")
      goal = SharedGoal.create!(user: author, book: create(:book), percentage: 0.5)
      allow(described_class).to receive(:enabled?).and_return(true)
      expect(SharedGoal.visible_to(create(:user))).not_to include(goal)
    end

    it "bounds what an account holds", :aggregate_failures do
      stub_const("LimitedInDemo::MAX", 1)
      user = create(:user)
      expect(create(:bookmark, user: user)).to be_persisted
      expect(build(:bookmark, user: user)).not_to be_valid
      expect(build(:bookmark)).to be_valid
    end

    it "makes no copy of the database" do
      expect(DatabaseBackupJob.perform_now).to be_nil
    end

    it "lets only admins upload", :aggregate_failures do
      expect(build(:user)).not_to be_can_upload
      expect(build(:user, :admin)).to be_can_upload
    end
  end
end
