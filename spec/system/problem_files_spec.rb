require "rails_helper"

RSpec.describe "Problem files", :library_roots, type: :system do
  def sign_in_admin
    admin = create(:user, :admin)
    visit new_session_path
    fill_in "Email address", with: admin.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_button?("account_menu_button")
  end

  it "shows a corrupted file with a readable reason and queues a retry" do
    library = create(:library)
    create(:book, library: library, status: "failed", relative_path: "novels/broken.epub", error_message: "Zip::Error: truncated archive", analyzed_at: 2.hours.ago)
    sign_in_admin

    visit problem_files_path
    expect(page).to have_content("Could not read this file").and have_content("novels/broken.epub")
    expect(page).to have_content("2 hours ago")
    find("button[aria-label='Retry novels/broken.epub']").click

    expect(page).to have_content("Queued")
    expect(page).to have_no_css("button[aria-label='Retry novels/broken.epub']")
  end

  it "repairs a damaged PDF from the problem files and the book page", skip: (Open3.capture2e("qpdf", "--version").last.nil? rescue "qpdf is not installed") do
    library = create(:library)
    path = Pathname(library.path).join("papyrus.pdf")
    Snugread::SampleBooks.pdf(path, title: "Papyrus", pages: 2, broken_xref: true)
    book = create(:book, library: library, status: "failed", format: "pdf", relative_path: "papyrus.pdf", title: "Papyrus",
                         error_message: Book::PDF_MALFORMED, checksum: Digest::SHA256.file(path).hexdigest, analyzed_at: 1.hour.ago)
    sign_in_admin

    visit problem_files_path
    expect(page).to have_content("The PDF is damaged").and have_no_content(Book::PDF_MALFORMED)
    find("button[aria-label='Try to repair papyrus.pdf']").click

    expect(page).to have_content("Repair queued").and have_content("Repairing")
    expect(page).to have_no_css("button[aria-label='Retry papyrus.pdf']")

    PdfRepairJob.perform_now(book.reload)
    visit book_path(book)
    expect(page).to have_content("Queued")
    expect(PDF::Reader.new(path.to_s).page_count).to eq(2)
  end
end
