require "rails_helper"

RSpec.describe Book do
  describe "#live_state" do
    it "follows the status and the running step" do
      book = build(:book, status: :pending)
      expect(book.live_state).to eq(:queued)
      book.activity = "extracting_cover"
      expect(book.live_state).to eq(:extracting_cover)
      book.status = :failed
      expect(book.live_state).to eq(:failed)
      expect(build(:book, status: :ready).live_state).to eq(:ready)
    end
  end
end
