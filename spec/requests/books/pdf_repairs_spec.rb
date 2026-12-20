require "rails_helper"

RSpec.describe "Books::PdfRepairs", :library_roots do
  let(:library) { create(:library) }
  let(:book) { create(:book, library:, relative_path: "papyrus.pdf", format: "pdf", status: "failed", error_message: Book::PDF_MALFORMED) }
  let(:admin) { create(:user, :admin) }

  it "shows the repairing pill at once and enqueues the repair in the admin's locale" do
    sign_in_as(admin)

    expect { post book_pdf_repair_path(book), headers: { "HTTP_REFERER" => problem_files_url } }
      .to have_enqueued_job(PdfRepairJob).with(book, "en")

    expect(response).to redirect_to(problem_files_url)
    expect(book.reload.live_state).to eq(:repairing)
  end

  it "offers the repair on the book page of a damaged PDF that was read anyway" do
    sign_in_as(admin)
    book.update!(status: "ready")

    get book_path(book)

    expect(response.body).to include("This PDF file is damaged").and include(book_pdf_repair_path(book))
  end

  it "explains why a read-only library has no repair, and refuses one" do
    sign_in_as(admin)
    external = create(:library, kind: :external, path: external_root.tap(&:mkpath).to_s)
    ext_book = create(:book, library: external, relative_path: "papyrus.pdf", format: "pdf", status: "failed", error_message: Book::PDF_MALFORMED)

    get book_path(ext_book)
    expect(response.body).to include("This library is read-only")
    expect(response.body).not_to include(book_pdf_repair_path(ext_book))

    expect { post book_pdf_repair_path(ext_book) }.not_to have_enqueued_job(PdfRepairJob)
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "refuses a book that is not a damaged PDF" do
    sign_in_as(admin)
    book.update!(error_message: "extractors.errors.pdf_encrypted")

    expect { post book_pdf_repair_path(book) }.not_to have_enqueued_job(PdfRepairJob)
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "404s for a member and enqueues nothing" do
    sign_in_as(create(:user))

    expect { post book_pdf_repair_path(book) }.not_to have_enqueued_job(PdfRepairJob)
    expect(response).to have_http_status(:not_found)
  end
end
