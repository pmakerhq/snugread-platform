require "rails_helper"

RSpec.describe "Problem files", :library_roots do
  let(:library) { create(:library) }
  let!(:failed) { create(:book, library: library, status: "failed", relative_path: "bad/<b>broken</b>.epub", error_message: "Zip::Error: <script>alert(1)</script>") }

  context "when signed in as admin" do
    before { sign_in_as(create(:user, :admin)) }

    it "lists failed books with an escaped technical detail and hides the others" do
      create(:book, library: library, status: "ready", relative_path: "fine.epub")
      create(:book, library: library, status: "failed", relative_path: "gone.epub", removed_at: Time.current)

      get problem_files_path

      expect(response.body).to include("Could not read this file").and include("&lt;script&gt;alert(1)&lt;/script&gt;")
      expect(response.body).not_to include("<script>alert(1)")
      expect(response.body).not_to include("fine.epub")
      expect(response.body).not_to include("gone.epub")
      expect(response.body).not_to include(library.path)
    end

    it "translates a stored error key without showing the raw key, and offers a repair for a damaged PDF" do
      pdf = create(:book, library: library, status: "failed", format: "pdf", relative_path: "papyrus.pdf", error_message: Book::PDF_MALFORMED)

      get problem_files_path

      expect(response.body).to include("The PDF is damaged").and include("Try to repair papyrus.pdf")
      expect(response.body).to include(book_pdf_repair_path(pdf))
      expect(response.body).not_to include(Book::PDF_MALFORMED)
    end

    it "filters by library" do
      other = create(:book, library: create(:library), status: "failed", relative_path: "other.epub")

      get problem_files_path(library_id: other.library_id)

      expect(response.body).to include("other.epub")
      expect(response.body).not_to include("broken")
    end

    it "shows the empty state" do
      failed.ready!
      get problem_files_path
      expect(response.body).to include("No problem files")
    end

    it "retries a book once" do
      expect { post retry_problem_file_path(failed) }.to have_enqueued_job(BookAnalysisJob).once
      expect(failed.reload).to be_pending
      expect(failed.error_message).to be_present
      expect { post retry_problem_file_path(failed) }.not_to have_enqueued_job(BookAnalysisJob)
    end

    it "replaces the row with a queued state through Turbo Stream" do
      post retry_problem_file_path(failed), as: :turbo_stream
      expect(response.body).to include("turbo-stream").and include("Queued")
    end

    it "retries every failed book of the filter" do
      other = create(:book, library: create(:library), status: "failed")

      expect { post retry_all_problem_files_path(library_id: library.id) }.to have_enqueued_job(BookAnalysisJob).once
      expect(failed.reload).to be_pending
      expect(other.reload).to be_failed
    end

    it "retries all failed books without filter" do
      create(:book, library: library, status: "failed")
      expect { post retry_all_problem_files_path }.to have_enqueued_job(BookAnalysisJob).twice
    end
  end

  context "when signed in as member" do
    before { sign_in_as(create(:user)) }

    it "forbids the page and the actions" do
      get problem_files_path
      expect(response).to have_http_status(:forbidden)
      expect { post retry_problem_file_path(failed) }.not_to have_enqueued_job(BookAnalysisJob)
      expect(response).to have_http_status(:forbidden)
      post retry_all_problem_files_path
      expect(response).to have_http_status(:forbidden)
    end
  end

  it "redirects anonymous visitors to sign in" do
    create(:user)
    get problem_files_path
    expect(response).to redirect_to(new_session_path)
  end
end
