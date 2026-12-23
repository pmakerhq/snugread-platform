require "rails_helper"

RSpec.describe Syncable do
  # Another connection must see committed data only, so these examples cannot run inside a transaction.
  describe "a client syncing while a library is deleted", :library_roots do
    self.use_transactional_tests = false

    let(:user) { create(:user) }
    let(:library) { create(:library) }
    let(:books) { create_list(:book, 3, library: library) }

    after do
      library.destroy! if library.persisted?
      user.destroy!
      Deletion.delete_all
    end

    # Runs the block on a second connection right before the deletion ends, and returns its result.
    def sync_during_deletion(&sync)
      result = nil
      last_statement = ->(*, payload) { result = Thread.new(&sync).value if payload[:sql].start_with?('DELETE FROM "libraries"') }
      ActiveSupport::Notifications.subscribed(last_statement, "sql.active_record") { library.destroy! }
      result
    end

    it "gets every deletion it has not seen in its next sync" do
      bookmarks = books.map { |book| create(:bookmark, user: user, book: book) }

      server_time, listed, listed_books = sync_during_deletion { [ Time.current, Bookmark.sync_for(user).map(&:id), Book.ids ] }

      deleted = Bookmark.sync_for(user, since: server_time).select(&:deleted).map(&:id)
      expect(listed - deleted).to be_empty
      expect(Bookmark.where(id: bookmarks)).to be_none
      expect(listed_books - Book.changed_since(server_time).select(&:deleted).map(&:id)).to be_empty
    end
  end
end
