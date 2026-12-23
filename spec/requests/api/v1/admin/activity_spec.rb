require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers -- rswag response groups each need their own setup

RSpec.describe "API v1 admin activity", :library_roots do
  include_context "with an API token"

  let(:book) { create(:book, title: "Emma") }
  let(:library) { create(:library) }

  path "/api/v1/admin/activity" do
    get "Read the background activity" do
      operationId "getActivity"
      tags "Administration: activity"
      description "What waits for an admin, and the background jobs. Each list holds 20 jobs at most; `attention.failed_jobs` counts all the failed ones."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the activity" do
        schema "$ref" => "#/components/schemas/Activity"
        before do
          solid_queue_job(MetadataEnrichmentJob.new(book.id), :running)
          solid_queue_job(MetadataEnrichmentJob.new(book.id, 1), scheduled_at: 10.minutes.from_now)
          solid_queue_job(BookOrganizeJob.new(book), :failed, error: Errno::ENOENT.new("/srv/books/a.epub"))
          solid_queue_job(DuplicateDetectionJob.new(book.id), :finished)
          solid_queue_job(LibraryScanJob.new(library))
        end

        run_test! do |response|
          activity = response.parsed_body
          expect(activity).to include("available" => true, "attention" => { "reviews" => 0, "duplicates" => 0, "problem_files" => 0, "failed_jobs" => 1 })
          expect(activity["running"]).to contain_exactly(include("kind" => "metadata_enrichment_job", "book_id" => book.id, "library_id" => nil, "subject_name" => "Emma"))
          expect(activity["waiting"]).to contain_exactly(include("kind" => "library_scan_job", "count" => 1, "jobs" => [ include("book_id" => nil, "library_id" => library.id) ]))
          expect(activity["scheduled"]).to contain_exactly(include("wait_reason" => "cooling_down"))
          expect(activity["failed"]).to contain_exactly(include("label" => "Organizing files", "failure_reason" => "missing_file"))
          expect(activity["finished"]).to contain_exactly(include("kind" => "duplicate_detection_job"))
        end
      end

      response "200", "labels follow the language of the account", document: false do
        let(:user) { create(:user, :admin, locale: "fr") }
        before { solid_queue_job(BookOrganizeJob.new(book), :failed) }

        run_test! { |response| expect(response.parsed_body.dig("failed", 0, "label")).to eq(I18n.t("background_jobs.kinds.book_organize_job", locale: :fr)) }
      end

      response "200", "no job queue", document: false do
        schema "$ref" => "#/components/schemas/Activity"
        before { allow(BackgroundJob).to receive(:available?).and_return(false) }

        run_test! { |response| expect(response.parsed_body).to include("available" => false, "running" => [], "waiting" => [], "failed" => []) }
      end

      include_context "with refusals of non-admins"
    end
  end

  path "/api/v1/admin/failed_jobs/{id}/retry" do
    parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }, description: "`id` of a failed job of the activity"
    let(:job) { solid_queue_job(SearchIndexJob.new(book.id), :failed) }
    let(:id) { job.id }

    post "Run a failed job again" do
      operationId "retryFailedJob"
      tags "Administration: activity"
      produces "application/json"
      security [ { bearer: [] } ]

      response "202", "the job is queued" do
        run_test! do
          expect(job.reload.failed_execution).to be_nil
          expect(job.ready_execution).to be_present
        end
      end

      include_context "with refusals of non-admins"

      response "404", "unknown job, or a job that did not fail" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:job) { solid_queue_job(SearchIndexJob.new(book.id)) }

        run_test!
      end
    end
  end

  path "/api/v1/admin/failed_jobs/{id}" do
    parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }, description: "`id` of a failed job of the activity"
    let(:job) { solid_queue_job(SearchIndexJob.new(book.id), :failed) }
    let(:id) { job.id }

    delete "Delete a failed job" do
      operationId "deleteFailedJob"
      tags "Administration: activity"
      produces "application/json"
      security [ { bearer: [] } ]

      response "204", "deleted" do
        run_test! { expect(SolidQueue::Job.exists?(job.id)).to be(false) }
      end

      include_context "with refusals of non-admins"

      response "404", "unknown job, or a job that did not fail" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:job) { solid_queue_job(SearchIndexJob.new(book.id)) }

        run_test! { expect(SolidQueue::Job.exists?(job.id)).to be(true) }
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers
