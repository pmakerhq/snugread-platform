require "rails_helper"

RSpec.describe "Bulk operations", :library_roots, type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:user, :admin) }
  let(:member) { create(:user) }
  let(:books) { create_list(:book, 3, status: "ready") }

  def post_bulk(action, ids: books.map(&:id), format: :html, **fields)
    post bulk_operations_path(format: format), params: { bulk_operation: { action: action, book_ids: ids, **fields } }
  end

  it "requires sign in" do
    admin
    post_bulk("set_language", language: "fr")
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in as an admin" do
    before { sign_in_as(admin) }

    BulkOperation::ADMIN_ACTIONS.each do |action|
      it "queues #{action}" do
        expect { post_bulk(action, series_name: "S", authors: "A", language: "fr", tags: "t", library_id: books.first.library_id) }
          .to have_enqueued_job(BulkOperationJob)

        operation = BulkOperation.last
        expect(operation).to have_attributes(user: admin, action: action, status: "pending", book_ids: books.map(&:id))
        expect(response).to redirect_to(operation)
      end
    end

    it "keeps only the parameters of the action" do
      post_bulk("set_language", language: "fr", tags: "ignored")

      expect(BulkOperation.last.params).to eq("language" => "fr")
    end

    it "answers a Turbo Stream with a toast linking to the summary" do
      post_bulk("set_language", format: :turbo_stream, language: "fr")

      expect(response.media_type).to eq(Mime[:turbo_stream])
      expect(response.body).to include('target="activity_indicator"')
      expect(response.body).to include(%(target="toasts")).and include(bulk_operation_path(BulkOperation.last)).and include("Working on 3 books.")
    end

    it "ignores unknown book ids" do
      post_bulk("set_language", ids: books.map(&:id) + [ 0, 9_999_999 ], language: "fr")

      expect(BulkOperation.last.book_ids).to eq(books.map(&:id))
    end

    it "rejects more than 100 books" do
      post_bulk("set_language", ids: (1..101).to_a, format: :turbo_stream, language: "fr")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Select at most 100 books at a time.")
      expect(BulkOperation.count).to eq(0)
    end

    it "rejects an empty selection" do
      post_bulk("set_language", ids: [ 9_999_999 ], language: "fr")

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq("Select at least one book.")
    end

    it "rejects an unknown action" do
      post_bulk("explode")

      expect(BulkOperation.count).to eq(0)
    end

    it "refuses someone else's collection" do
      post_bulk("add_to_collection", collection_id: create(:collection).id)

      expect(response).to have_http_status(:not_found)
      expect(BulkOperation.count).to eq(0)
    end

    it "accepts its own collection" do
      collection = create(:collection, user: admin)

      post_bulk("add_to_collection", collection_id: collection.id)

      expect(BulkOperation.last.params).to eq("collection_id" => collection.id.to_s)
    end

    it "limits the rate" do
      20.times { post_bulk("set_language", language: "fr") }
      post_bulk("set_language", language: "fr")

      expect(response).to have_http_status(:too_many_requests)
    end
  end

  context "when signed in as a member" do
    before { sign_in_as(member) }

    BulkOperation::ADMIN_ACTIONS.each do |action|
      it "forbids #{action}" do
        expect { post_bulk(action, language: "fr") }.not_to have_enqueued_job(BulkOperationJob)

        expect(response).to have_http_status(:forbidden)
        expect(BulkOperation.count).to eq(0)
      end
    end

    it "adds books to one of their collections" do
      collection = create(:collection, user: member)

      expect { post_bulk("add_to_collection", collection_id: collection.id) }.to have_enqueued_job(BulkOperationJob)
      expect(response).to redirect_to(BulkOperation.last)
    end

    it "cannot use someone else's collection" do
      post_bulk("add_to_collection", collection_id: create(:collection, user: admin).id)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "show" do
    let(:operation) do
      admin.bulk_operations.create!(action: "set_language", book_ids: [ 1 ], status: "completed", succeeded_count: 1, failed_count: 1,
                                    failures: [ { book_id: 2, title: "Emma", error: "This book no longer exists." } ])
    end

    it "shows the summary to its owner" do
      sign_in_as(admin)

      get bulk_operation_path(operation)

      expect(response.body).to include("Set language").and include("Completed").and include("1 done, 1 failed")
        .and include("Emma").and include("This book no longer exists.").and include("turbo-cable-stream-source")
    end

    it "is a 404 for another user, administrators included" do
      sign_in_as(create(:user, :admin))

      get bulk_operation_path(operation)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "selection on list pages" do
    let(:library) { create(:library) }

    before { create(:book, library: library, title: "Emma", sort_title: "emma", status: "ready") }

    it "offers every action to an admin" do
      sign_in_as(admin)

      get library_path(library.slug)

      expect(response.body).to include("Select Emma").and include("Remove").and include("Set the series").and include("Add to collection")
    end

    it "offers only the collection action to a member" do
      sign_in_as(member)

      get library_path(library.slug)

      expect(response.body).to include("Select Emma").and include("Add to collection")
      expect(response.body).not_to include("Set the series")
      expect(response.body).not_to include("Remove from library")
    end
  end
end
