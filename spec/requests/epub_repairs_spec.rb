require "rails_helper"

RSpec.describe "EpubRepairs", :library_roots do
  let(:library) { create(:library) }
  let(:book) { create(:book, library: library, title: "Emma", status: "ready") }

  context "when signed in as admin" do
    before { sign_in_as(create(:user, :admin)) }

    it "lists repairs with a status word, filtered by status and library" do
      create(:epub_repair, book: book, status: "repaired", fixes: [ { code: "missing_language", entry: "OEBPS/content.opf", detail: "added" } ])
      other = create(:book, title: "Persuasion", status: "ready")
      create(:epub_repair, book: other, status: "failed")

      get epub_repairs_path

      expect(response.body).to include("Emma").and include("Persuasion").and include("Repaired").and include("Failed")

      get epub_repairs_path(status: "failed")
      expect(response.body).to include("Persuasion")
      expect(response.body).not_to include(">Emma<")

      get epub_repairs_path(library_id: library.id)
      expect(response.body).to include("Emma")
      expect(response.body).not_to include("Persuasion")
    end

    it "shows the empty state" do
      get epub_repairs_path
      expect(response.body).to include("No repairs yet")
    end

    it "shows the full report with the backup date" do
      backup = FileBackup.create!(original_path: "/x/emma.epub", backup_path: "#{FileBackups.root}/files/emma.epub", checksum: "a" * 64, file_size: 1, reason: "repair")
      repair = create(:epub_repair, book: book, status: "repaired", file_backup: backup,
                      issues_before: [ { code: "broken_toc_link", entry: "OEBPS/toc.ncx", detail: "x" } ],
                      fixes: [ { code: "broken_toc_link", entry: "OEBPS/toc.ncx", detail: "removed entry x" } ])

      get epub_repair_path(repair)

      expect(response.body).to include("Repaired").and include("Original kept").and include("removed entry x").and include("OEBPS/toc.ncx")
    end

    it "shows a translated reason for a known failure and escapes free text" do
      repair = create(:epub_repair, book: book, status: "failed", error_message: "RuntimeError: <script>alert(1)</script>")
      get epub_repair_path(repair)
      expect(response.body).to include("The repair failed.").and include("&lt;script&gt;")
      expect(response.body).not_to include("<script>alert(1)")

      repair.update!(error_message: "epub_repairs.errors.protected")
      get epub_repair_path(repair)
      expect(response.body).to include("This file is protected")
    end
  end

  it "404s for a member" do
    sign_in_as(create(:user))
    get epub_repairs_path
    expect(response).to have_http_status(:not_found)
  end
end
