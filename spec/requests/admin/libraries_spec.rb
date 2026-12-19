require "rails_helper"

RSpec.describe "Admin libraries", :library_roots do
  let!(:admin) { create(:user, :admin) }

  context "when signed in as admin" do
    before { sign_in_as(admin) }

    it "shows the empty state" do
      get admin_libraries_path
      expect(response.body).to include("No library yet")
    end

    it "shows book counts by status on the library page" do
      library = create(:library)
      create_list(:book, 2, library: library, status: "ready")
      create(:book, library: library, status: "failed")

      get admin_library_path(library)

      expect(response.body).to include('Ready: 2').and include('Failed: 1').and include('Missing: 0')
    end

    it "creates a managed library and its folder" do
      post admin_libraries_path, params: { library: { name: "Novels", kind: "managed" } }
      library = Library.last
      expect(response).to redirect_to(admin_library_path(library))
      expect(File.directory?(library.path)).to be(true)
      expect(library).to be_writable
    end

    it "creates a read-only external library" do
      folder = external_root.join("comics").tap(&:mkpath)
      post admin_libraries_path, params: { library: { name: "Comics", kind: "external", path: folder.to_s } }
      expect(Library.last).not_to be_writable
    end

    it "rejects an external path outside the allowed roots" do
      post admin_libraries_path, params: { library: { name: "Bad", kind: "external", path: roots_dir.to_s } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(Library.count).to eq(0)
    end

    it "lists and shows libraries" do
      library = Library.create!(name: "Novels", kind: :managed)
      get admin_libraries_path
      expect(response.body).to include("Novels", library.path)
      get admin_library_path(library)
      expect(response).to have_http_status(:ok)
    end

    it "updates name and writable but never path or kind" do
      folder = external_root.join("comics").tap(&:mkpath)
      library = Library.create!(name: "Comics", kind: :external, path: folder.to_s)
      patch admin_library_path(library), params: { library: { name: "Manga", writable: "1", path: "/tmp", kind: "managed", slug: "x" } }
      library.reload
      expect([ library.name, library.writable, library.path, library.kind, library.slug ]).to eq([ "Manga", true, folder.realpath.to_s, "external", "comics" ])
    end

    it "ignores writable on a managed library update" do
      library = Library.create!(name: "Novels", kind: :managed)
      patch admin_library_path(library), params: { library: { name: "Fiction", writable: "0" } }
      expect(library.reload).to be_writable
    end

    it "destroys the record and leaves files on disk" do
      library = Library.create!(name: "Novels", kind: :managed)
      file = File.join(library.path, "book.epub")
      FileUtils.touch(file)
      expect { delete admin_library_path(library) }.to change(Library, :count).by(-1)
      expect(File.exist?(file)).to be(true)
    end
  end

  it "hides every page from members" do
    sign_in_as(create(:user))
    get admin_libraries_path
    expect(response).to have_http_status(:not_found)
    post admin_libraries_path, params: { library: { name: "X", kind: "managed" } }
    expect(response).to have_http_status(:not_found)
    expect(Library.count).to eq(0)
  end
end
