require "rails_helper"

RSpec.describe Book, :library_roots do
  subject(:book) { build(:book, library: library) }

  let(:library) { create(:library) }

  it { is_expected.to be_valid }
  it { is_expected.to validate_presence_of(:relative_path) }
  it { is_expected.to validate_presence_of(:checksum) }
  it { is_expected.to validate_uniqueness_of(:relative_path).scoped_to(:library_id) }
  it { is_expected.to define_enum_for(:format).with_values(epub: "epub", pdf: "pdf", cbz: "cbz", cbr: "cbr", mobi: "mobi", azw3: "azw3").backed_by_column_of_type(:string).with_prefix }

  it "defaults to pending with empty metadata bookkeeping" do
    book.save!
    expect(book).to be_pending
    expect(book.locked_fields).to eq([])
    expect(book.metadata_sources).to eq({})
  end

  it "scopes present, missing and failed" do
    ready = create(:book, library: library, status: "ready")
    gone = create(:book, library: library, status: "missing")
    broken = create(:book, library: library, status: "failed")

    expect(described_class.present).to contain_exactly(ready, broken)
    expect(described_class.missing).to contain_exactly(gone)
    expect(described_class.failed).to contain_exactly(broken)
  end

  describe "#absolute_path" do
    it "joins the library path and the relative path" do
      book.relative_path = "Author/Title.epub"
      expect(book.absolute_path).to eq(File.join(library.path, "Author/Title.epub"))
    end

    it "refuses paths leaving the library" do
      [ "../secret.epub", "a/../../secret.epub", "/etc/passwd" ].each do |bad|
        book.relative_path = bad
        expect { book.absolute_path }.to raise_error(ArgumentError)
      end
    end
  end
end
