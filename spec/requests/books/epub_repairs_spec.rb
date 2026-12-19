require "rails_helper"

RSpec.describe "Books::EpubRepairs", :library_roots do
  let(:library) { create(:library) }
  let(:book) { create(:book, library: library, relative_path: "emma.epub", status: "ready") }
  let(:admin) { create(:user, :admin) }

  it "enqueues a repair for an admin and answers with the live panel" do
    sign_in_as(admin)

    expect { post book_epub_repairs_path(book), as: :turbo_stream }.to have_enqueued_job(EpubRepairJob).with(book, admin)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("<turbo-stream").and include("epub_repair_book_#{book.id}").and include("Repairing")
  end

  it "redirects with a notice without Turbo" do
    sign_in_as(admin)

    post book_epub_repairs_path(book)

    expect(response).to redirect_to(book_path(book))
  end

  it "refuses a read-only library" do
    sign_in_as(admin)
    external = create(:library, kind: :external, path: external_root.tap(&:mkpath).to_s)
    ext_book = create(:book, library: external)

    expect { post book_epub_repairs_path(ext_book) }.not_to have_enqueued_job(EpubRepairJob)

    expect(response).to have_http_status(:forbidden)
  end

  it "404s for a member and enqueues nothing" do
    sign_in_as(create(:user))

    expect { post book_epub_repairs_path(book) }.not_to have_enqueued_job(EpubRepairJob)

    expect(response).to have_http_status(:not_found)
  end

  it "is rate limited" do
    sign_in_as(admin)
    10.times { post book_epub_repairs_path(book) }

    post book_epub_repairs_path(book)

    expect(response).to have_http_status(:too_many_requests)
  end
end
