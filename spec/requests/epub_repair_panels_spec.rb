require "rails_helper"

RSpec.describe "EPUB repair on the book and library pages", :library_roots do
  let(:library) { create(:library) }
  let(:book) { create(:book, library: library, title: "Emma", status: "ready") }

  it "shows the panel to admins on EPUB book pages only" do
    sign_in_as(create(:user, :admin))

    get book_path(book)
    expect(response.body).to include("EPUB health").and include("Check EPUB").and include("turbo-cable-stream-source")

    get book_path(create(:book, library: library, relative_path: "x.pdf", format: "pdf", status: "ready"))
    expect(response.body).not_to include("EPUB health")
  end

  it "hides the panel from members" do
    sign_in_as(create(:user))
    get book_path(book)
    expect(response.body).not_to include("EPUB health")
  end

  it "offers 'Repair all EPUBs' with a confirmation counting the EPUBs, on writable libraries" do
    book
    sign_in_as(create(:user, :admin))

    get library_path(library.slug)

    expect(response.body).to include("Repair all EPUBs").and include("Check and repair 1 EPUB?").and include(epub_repairs_path(library_id: library.id))
  end

  it "offers no repair on a read-only library" do
    external = create(:library, kind: :external, path: external_root.tap(&:mkpath).to_s)
    create(:book, library: external, status: "ready")
    sign_in_as(create(:user, :admin))

    get library_path(external.slug)

    expect(response.body).not_to include("Repair all EPUBs")
  end
end
