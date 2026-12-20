require "rails_helper"

RSpec.describe "Admin activity", :library_roots do
  let(:book) { create(:book, title: "Astérix tome 36") }

  context "when signed in as admin" do
    before { sign_in_as(create(:user, :admin)) }

    it "shows running, waiting, scheduled, failed and finished jobs in plain words" do
      solid_queue_job(MetadataEnrichmentJob.new(book.id), :running)
      solid_queue_job(SearchIndexJob.new(book.id))
      solid_queue_job(MetadataEnrichmentJob.new(book.id, 1), scheduled_at: 10.minutes.from_now)
      solid_queue_job(BookOrganizeJob.new(book), :failed, error: Errno::ENOENT.new("/srv/books/a.epub"))
      solid_queue_job(DuplicateDetectionJob.new(book.id), :finished)

      get admin_activity_path

      expect(response.body).to include("Looking up metadata").and include("Astérix tome 36").and include(book_path(book))
      expect(response.body).to include("Indexing for search")
      expect(response.body).to include("Metadata services cooling down until")
      expect(response.body).to include("The file is missing").and include("Retry Organizing files · Astérix tome 36")
      expect(response.body).to include("Looking for duplicates")
      expect(response.body).to include('href="/jobs"')
    end

    it "shows what needs attention" do
      create(:book, status: "failed")
      get admin_activity_path
      expect(response.body).to include("Needs your attention").and include("Problem files")
    end

    it "counts what needs attention on the account menu, with words, and the failed jobs in the menu" do
      create(:book, status: "failed")
      solid_queue_job(SearchIndexJob.new(book.id), :failed)

      get root_path

      expect(response.body).to include("2 items need your attention").and include("1 failed job")
    end

    it "retries a failed job" do
      job = solid_queue_job(SearchIndexJob.new(book.id), :failed)

      post retry_admin_failed_job_path(job.id)

      expect(response).to redirect_to(admin_activity_path)
      expect(job.reload.failed_execution).to be_nil
      expect(job.ready_execution).to be_present
    end

    it "discards a failed job" do
      job = solid_queue_job(SearchIndexJob.new(book.id), :failed)

      delete admin_failed_job_path(job.id)

      expect(response).to redirect_to(admin_activity_path)
      expect(SolidQueue::Job.exists?(job.id)).to be(false)
    end

    # The dashboard itself needs the Solid Queue adapter, which tests replace: its guard is what matters here.
    it "guards the jobs dashboard with the admin session instead of a password" do
      expect(MissionControl::Jobs::ApplicationController.superclass).to eq(Admin::BaseController)
      expect(MissionControl::Jobs.http_basic_auth_enabled).to be(false)
    end
  end

  context "when signed in as a member" do
    before { sign_in_as(create(:user)) }

    it "shows no attention badge" do
      create(:book, status: "failed")
      get root_path
      expect(response.body).not_to include("need your attention")
    end

    it "hides the page, its actions and the jobs dashboard" do
      job = solid_queue_job(SearchIndexJob.new(book.id), :failed)

      get admin_activity_path
      expect(response).to have_http_status(:not_found)
      post retry_admin_failed_job_path(job.id)
      expect(response).to have_http_status(:not_found)
      delete admin_failed_job_path(job.id)
      expect(response).to have_http_status(:not_found)
      expect(job.reload.failed_execution).to be_present
      get "/jobs"
      expect(response).to have_http_status(:not_found)
    end
  end

  it "asks a visitor to sign in before the jobs dashboard" do
    create(:user, :admin)
    get "/jobs"
    expect(response).to redirect_to("http://www.example.com/session/new")
  end
end
