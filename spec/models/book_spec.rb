require "rails_helper"

# == Schema Information
#
# Table name: books
#
#  id               :integer          not null, primary key
#  checksum         :string(64)       not null
#  description      :text
#  error_message    :text
#  file_mtime       :datetime         not null
#  file_size        :bigint           not null
#  format           :string           not null
#  isbn             :string
#  language         :string
#  locked_fields    :json             not null
#  metadata_sources :json             not null
#  page_count       :integer
#  published_on     :date
#  publisher        :string
#  relative_path    :string           not null
#  removed_at       :datetime
#  series_position  :decimal(8, 2)
#  sort_title       :string
#  status           :string           default("pending"), not null
#  title            :string
#  word_count       :integer
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  library_id       :integer          not null
#  series_id        :integer
#
# Indexes
#
#  index_books_on_checksum                      (checksum)
#  index_books_on_isbn                          (isbn)
#  index_books_on_library_id                    (library_id)
#  index_books_on_library_id_and_relative_path  (library_id,relative_path) UNIQUE
#  index_books_on_series_id                     (series_id)
#  index_books_on_status                        (status)
#
# Foreign Keys
#
#  library_id  (library_id => libraries.id)
#  series_id   (series_id => series.id)
#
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
