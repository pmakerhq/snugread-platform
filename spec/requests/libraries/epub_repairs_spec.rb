require "rails_helper"

RSpec.describe "Libraries::EpubRepairs", :library_roots do
  let(:library) { create(:library) }
  let(:admin) { create(:user, :admin) }

  it "enqueues one job per EPUB of a writable library, skipping other formats, removed and repaired books" do
    epubs = create_list(:book, 2, library: library, file_mtime: 1.day.ago)
    create(:book, library: library, relative_path: "a.pdf", format: "pdf")
    create(:book, library: library, removed_at: Time.current)
    repaired = create(:book, library: library, file_mtime: 1.day.ago)
    create(:epub_repair, book: repaired, status: "repaired")
    sign_in_as(admin)

    expect { post library_epub_repairs_path(library) }.to have_enqueued_job(EpubRepairJob).exactly(2).times

    expect(response).to redirect_to(library_path(library.slug))
    expect(flash[:notice]).to eq("2 EPUBs queued for repair")
    epubs.each { |book| expect(EpubRepairJob).to have_been_enqueued.with(book, admin) }
  end

  it "repairs again a book whose file changed after its last repair" do
    book = create(:book, library: library, file_mtime: 1.minute.from_now)
    create(:epub_repair, book: book, status: "repaired")
    sign_in_as(admin)

    expect { post library_epub_repairs_path(library) }.to have_enqueued_job(EpubRepairJob).with(book, admin)
  end

  it "refuses a read-only library" do
    external = create(:library, kind: :external, path: external_root.tap(&:mkpath).to_s)
    create(:book, library: external)
    sign_in_as(admin)

    expect { post library_epub_repairs_path(external) }.not_to have_enqueued_job(EpubRepairJob)

    expect(response).to have_http_status(:forbidden)
  end

  it "404s for a member" do
    sign_in_as(create(:user))
    expect { post library_epub_repairs_path(library) }.not_to have_enqueued_job(EpubRepairJob)
    expect(response).to have_http_status(:not_found)
  end

  it "is rate limited" do
    sign_in_as(admin)
    10.times { post library_epub_repairs_path(library) }

    post library_epub_repairs_path(library)

    expect(response).to have_http_status(:too_many_requests)
  end
end
