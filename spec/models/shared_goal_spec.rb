require "rails_helper"

# == Schema Information
#
# Table name: shared_goals
#
#  id         :integer          not null, primary key
#  page       :integer
#  percentage :decimal(5, 4)    not null
#  title      :string
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  book_id    :integer          not null
#  user_id    :integer          not null
#
# Indexes
#
#  index_shared_goals_on_book_id              (book_id)
#  index_shared_goals_on_user_id_and_book_id  (user_id,book_id) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id) ON DELETE => cascade
#
RSpec.describe SharedGoal, :library_roots do
  let(:book) { novel(create(:library)) }
  let(:camille) { create(:user, name: "Camille") }
  let(:ana) { create(:user, name: "Ana") }
  let(:stop) { section(book, "two").end_fraction.floor(4) }
  let(:goal) { described_class.start!(user: camille, book:, percentage: stop) }

  def reached(user) = goal.members.find_by!(user:).reached

  it "stops at the end of a chapter and keeps its title" do
    expect(goal).to have_attributes(title: "Chapter two", percentage: stop)
    expect(goal.members.sole).to have_attributes(user: camille, status: "joined", reached: false)
  end

  it "needs the name others will see" do
    nameless = create(:user)
    expect { described_class.start!(user: nameless, book:, percentage: 0.5) }.to raise_error(ActiveRecord::RecordInvalid)
    expect { goal.join!(nameless) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(described_class.where(user: nameless)).to be_empty
  end

  it "refuses a place outside the book" do
    [ 0, -1, 1.2, "nowhere", nil ].each do |percentage|
      expect { described_class.start!(user: camille, book:, percentage:) }.to raise_error(ActiveRecord::RecordInvalid), percentage.inspect
    end
  end

  it "keeps the previous goal when the new one is refused" do
    goal
    expect { described_class.start!(user: camille, book:, percentage: 3) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(described_class.exists?(goal.id)).to be(true)
  end

  it "says who got there, whatever they do afterwards" do
    goal.join!(ana)
    read_to(ana, book, "one")
    expect(reached(ana)).to be(false)
    read_to(ana, book, "two")
    expect(reached(ana)).to be(true)
    read_to(ana, book, "one")
    expect(reached(ana)).to be(true)
    goal.join!(ana) # a second tap, or a client that asks again
    expect(reached(ana)).to be(true)
    expect(reached(camille)).to be(false)
  end

  it "counts what was read without network on the way, once joined" do
    before_joining = { percentage: stop, locator: { "locations" => {} }, read_at: 1.hour.ago }
    goal.join!(ana)
    here = { user: ana, book:, percentage: 0.1, locator: { "locations" => { "totalProgression" => 0.1 } } }
    ReadingProgress.save_for!(**here, trail: [ before_joining ])
    expect(reached(ana)).to be(false)
    travel_to 1.hour.from_now do
      ReadingProgress.save_for!(**here, trail: [ before_joining.merge(read_at: 10.minutes.ago) ])
    end
    expect(reached(ana)).to be(true)
  end

  it "counts what was read before joining, and forgets it on leaving" do
    read_to(ana, book, "three")
    goal.join!(ana)
    expect(reached(ana)).to be(true)
    goal.leave!(ana)
    expect(goal.members.find_by!(user: ana)).to have_attributes(status: "declined", reached: false)
    expect(goal.reload.joined_members.map(&:user)).to eq([ camille ])
  end

  it "counts a book marked as read by hand, and the end of a book from where it counts as finished" do
    goal.join!(ana)
    ReadStatus.set(user: ana, book:, status: :read)
    expect(reached(ana)).to be(true)

    whole = described_class.start!(user: ana, book:, percentage: 1)
    whole.join!(camille)
    read_to(camille, book, "three", share: 0.99)
    expect(whole.members.find_by!(user: camille)).to be_reached
  end

  it "starts from nothing: the next goal replaces the first, and everyone joins again" do
    goal.join!(ana)
    following = described_class.start!(user: camille, book:, percentage: 1)
    expect(described_class.where(user: camille)).to eq([ following ])
    expect(following.members.map(&:user)).to eq([ camille ])
  end

  it "ends when who started it leaves, and hides with their account or the book" do
    goal
    expect(described_class.visible_to(ana)).to eq([ goal ])
    camille.update!(disabled_at: Time.current)
    expect(described_class.visible_to(ana)).to be_empty
    camille.update!(disabled_at: nil)
    book.update!(removed_at: Time.current)
    expect(described_class.visible_to(ana)).to be_empty
    book.update!(removed_at: nil)
    goal.leave!(camille)
    expect(described_class.exists?(goal.id)).to be(false)
  end

  it "keeps out someone who was removed, from the next goal too" do
    goal.join!(ana)
    goal.remove!(goal.members.find_by!(user: ana))
    expect(described_class.visible_to(ana)).to be_empty
    expect { goal.join!(ana) }.to raise_error(ActiveRecord::RecordNotFound)
    goal.leave!(ana)
    following = described_class.start!(user: camille, book:, percentage: 1)
    expect(described_class.visible_to(ana)).to be_empty
    expect(described_class.visible_to(create(:user))).to eq([ following ])
  end

  it "tells everyone in when someone joins, gets there or leaves" do
    goal
    allow(ReadingTogether).to receive(:refresh)
    goal.join!(ana)
    expect(ReadingTogether).to have_received(:refresh).with(contain_exactly(camille, ana)).once
    read_to(ana, book, "one")
    expect(ReadingTogether).to have_received(:refresh).once
    read_to(ana, book, "two")
    read_to(ana, book, "three")
    expect(ReadingTogether).to have_received(:refresh).twice
    goal.leave!(ana)
    expect(ReadingTogether).to have_received(:refresh).with(contain_exactly(camille, ana)).exactly(3).times
  end

  it "takes a no for an answer without telling anyone" do
    goal
    allow(ReadingTogether).to receive(:refresh)
    goal.leave!(ana)
    expect(described_class.pending_for(ana)).to be_empty
    expect(described_class.visible_to(ana)).to eq([ goal ])
    expect(ReadingTogether).to have_received(:refresh).with([ ana ]).once
  end

  it "gives the title of the chapter to who chose it or got there" do
    goal.join!(ana)
    expect(goal.reload.title_for(camille)).to eq("Chapter two")
    expect(goal.title_for(ana)).to be_nil
    read_to(ana, book, "two")
    expect(goal.reload.title_for(ana)).to eq("Chapter two")
  end

  it "goes with the account that started it or joined it" do
    goal.join!(ana)
    ana.destroy!
    expect(goal.reload.members.map(&:user)).to eq([ camille ])
    camille.destroy!
    expect(described_class.count).to eq(0)
  end

  describe SharedGoal::StoppingPoints do
    it "lists the ends of the chapters, then the end of the book" do
      expect(described_class.new(book).to_a.map(&:title)).to eq([ "Chapter one", "Chapter two", nil ])
      expect(described_class.new(book).to_a.last.percentage).to eq(1)
    end

    it "lists shares of a book without chapters" do
      expect(described_class.new(create(:book)).to_a.map(&:percentage)).to eq([ 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1 ])
    end

    it "measures a page as the reader of the format does" do
      pdf = described_class.new(create(:book, format: "pdf", page_count: 101))
      comic = described_class.new(create(:book, format: "cbz", page_count: 100))
      expect(pdf.find(page: "51")).to eq(percentage: 0.5, page: 51)
      expect(pdf.find(page: 1)[:percentage]).to be_positive
      expect(comic.find(page: 50)).to eq(percentage: 0.5, page: 50)
      expect(comic.find(page: 100)).to eq(percentage: 1, page: 100)
      expect([ comic.find(page: 101), comic.find(page: -1), comic.find(page: "x") ]).to all(eq(percentage: 0))
    end
  end
end
