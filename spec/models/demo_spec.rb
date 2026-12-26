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

    it "lets only admins upload", :aggregate_failures do
      expect(build(:user)).not_to be_can_upload
      expect(build(:user, :admin)).to be_can_upload
    end
  end
end
