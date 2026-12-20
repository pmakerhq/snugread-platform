require "rails_helper"

# == Schema Information
#
# Table name: books
#
#  id                        :integer          not null, primary key
#  activity                  :string
#  ai_suggestion             :json
#  analyzed_at               :datetime
#  checksum                  :string(64)       not null
#  description               :text
#  duplicate_key             :string
#  enriched_at               :datetime
#  error_message             :text
#  estimated_reading_minutes :integer
#  file_mtime                :datetime         not null
#  file_size                 :bigint           not null
#  format                    :string           not null
#  identified_at             :datetime
#  image_only                :boolean          default(FALSE), not null
#  isbn                      :string
#  language                  :string
#  locked_fields             :json             not null
#  metadata_sources          :json             not null
#  page_count                :integer
#  published_on              :date
#  publisher                 :string
#  relative_path             :string           not null
#  removed_at                :datetime
#  search_indexed_at         :datetime
#  series_position           :decimal(8, 2)
#  sort_title                :string
#  status                    :string           default("pending"), not null
#  title                     :string
#  verified_at               :datetime
#  word_count                :integer
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  library_id                :integer          not null
#  series_id                 :integer
#
# Indexes
#
#  index_books_on_checksum                       (checksum)
#  index_books_on_duplicate_key                  (duplicate_key)
#  index_books_on_estimated_reading_minutes      (estimated_reading_minutes)
#  index_books_on_isbn                           (isbn)
#  index_books_on_library_and_title_order        (library_id, removed_at, lower(sort_title), id)
#  index_books_on_library_id                     (library_id)
#  index_books_on_library_id_and_created_at      (library_id,created_at)
#  index_books_on_library_id_and_relative_path   (library_id,relative_path) UNIQUE
#  index_books_on_series_id                      (series_id)
#  index_books_on_series_id_and_series_position  (series_id,series_position)
#  index_books_on_status                         (status)
#  index_books_on_status_and_library_id          (status,library_id)
#  index_books_on_title_order                    (removed_at, lower(sort_title), id)
#  index_books_on_updated_at_and_id              (updated_at,id)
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

  describe "#readable_path", :library_roots do
    let(:library) { create(:library) }
    let(:root) { Pathname(library.path) }
    let(:book) { build(:book, library: library, relative_path: "a/emma.epub") }

    it "returns the real path of an existing file" do
      root.join("a").mkpath
      root.join("a/emma.epub").write("x")
      expect(book.readable_path).to eq(root.join("a/emma.epub").realpath.to_s)
    end

    it "is nil for a missing file, a removed book and a path leaving the library" do
      expect(book.readable_path).to be_nil
      book.relative_path = "../x.epub"
      expect(book.readable_path).to be_nil
      book.relative_path = "/etc/passwd"
      expect(book.readable_path).to be_nil
    end

    it "is nil for a symlink resolving outside the library" do
      outside = Pathname(Dir.mktmpdir).join("secret.epub").tap { |file| file.write("x") }
      File.symlink(outside, root.join("link.epub"))
      book.relative_path = "link.epub"
      expect(book.readable_path).to be_nil
    end
  end

  describe ".problem_files" do
    it "lists failed books that are not removed" do
      failed = create(:book, library: library, status: "failed")
      create(:book, library: library, status: "ready")
      create(:book, library: library, status: "failed", removed_at: Time.current)

      expect(described_class.problem_files).to contain_exactly(failed)
    end
  end

  describe "#error_reason" do
    it "translates an extractor i18n key" do
      book.error_message = "extractors.errors.empty_file"
      expect(book.error_reason).to eq("The file is empty")
      I18n.with_locale(:fr) { expect(book.error_reason).to eq("Le fichier est vide") }
    end

    it "falls back to a generic reason for an unknown key or raw text" do
      [ "extractors.errors.nope", "Errno::EIO: Input/output error" ].each do |message|
        book.error_message = message
        expect(book.error_reason).to eq("Could not read this file")
      end
    end

    it "falls back to generic when the key needs interpolation details" do
      book.error_message = "extractors.errors.unsafe_entry"
      expect(book.error_reason).to eq("Could not read this file")
    end

    it "is nil without an error" do
      expect(book.error_reason).to be_nil
    end
  end

  describe "API sync touches" do
    let(:book) { create(:book, updated_at: 1.day.ago) }

    it "bumps updated_at when an author is renamed" do
      author = Author.create!(name: "Ada Lovelace")
      book.book_authors.create!(author: author, role: "author")
      book.update_columns(updated_at: 1.day.ago)
      author.update!(name: "Ada King")
      expect(book.reload.updated_at).to be > 1.hour.ago
    end

    it "bumps updated_at when a tag is linked" do
      book.tags << Tag.create!(name: "Poetry")
      expect(book.reload.updated_at).to be > 1.hour.ago
    end

    it "bumps updated_at when a cover is attached" do
      book.cover.attach(io: StringIO.new(EpubBuilder::PNG), filename: "cover.png", content_type: "image/png")
      expect(book.reload.updated_at).to be > 1.hour.ago
    end
  end

  describe "review state" do
    it "needs review when the title or authors are a guess or an AI suggestion waits, the same in SQL" do
      confirmed = create(:book, library: library, status: "ready", metadata_sources: { "title" => "bnf", "authors" => "file" })
      guessed = create(:book, library: library, status: "ready", metadata_sources: { "title" => "path", "authors" => "bnf" })
      suggested = create(:book, library: library, status: "ready", metadata_sources: confirmed.metadata_sources, ai_suggestion: { "title" => "X" })
      no_author = create(:book, library: library, status: "ready", metadata_sources: { "title" => "file" })
      create(:book, library: library, status: "failed")

      expect(described_class.needs_review).to contain_exactly(guessed, suggested, no_author)
      expect([ confirmed, guessed, suggested, no_author ].select(&:needs_review?)).to contain_exactly(guessed, suggested, no_author)
    end
  end

  describe "browse scopes" do
    it "lists pending and ready books that are not removed" do
      ready = create(:book, library: library, status: "ready")
      pending = create(:book, library: library, status: "pending")
      create(:book, library: library, status: "failed")
      create(:book, library: library, status: "missing")
      create(:book, library: library, status: "ready", removed_at: Time.current)

      expect(described_class.browsable).to contain_exactly(ready, pending)
    end

    it "orders series volumes with fractional positions and unnumbered books last" do
      series = Series.create!(name: "Cycle")
      books = { "b" => nil, "a" => nil, "two" => 2, "half" => 1.5, "one" => 1 }.map do |title, position|
        create(:book, library: library, series: series, title: title, sort_title: title, series_position: position)
      end

      expect(series.books.in_series_order.map(&:title)).to eq(%w[one half two a b])
      expect(books.size).to eq(5)
    end

    it "sorts by title, recent addition and first author" do
      zola = Author.for_name("Emile Zola")
      austen = Author.for_name("Jane Austen")
      first = create(:book, library: library, title: "Beta", sort_title: "beta", created_at: 2.days.ago)
      second = create(:book, library: library, title: "Alpha", sort_title: "alpha", created_at: 1.day.ago)
      first.book_authors.create!(author: austen, position: 0)
      second.book_authors.create!(author: zola, position: 0)

      expect(described_class.sorted_by("title")).to eq([ second, first ])
      expect(described_class.sorted_by("added")).to eq([ second, first ])
      expect(described_class.sorted_by("author")).to eq([ first, second ])
      expect(described_class.sorted_by("nonsense")).to eq([ second, first ])
    end

    it "sorts by title case-insensitively, reading the page from the title order index" do
      library = create(:library)
      upper = create(:book, library: library, sort_title: "Beta")
      lower = create(:book, library: library, sort_title: "alpha")
      grid = library.books.listable.sorted_by("title").limit(48)
      plan = ->(relation) { described_class.connection.select_rows("EXPLAIN QUERY PLAN #{relation.to_sql}").map(&:last).join(" ") }

      expect(grid).to eq([ lower, upper ])
      all_books = BookFilter.new.to_relation(create(:user)).limit(48)
      expect(plan.(grid)).to include("index_books_on_library_and_title_order")
      expect(plan.(all_books)).to include("index_books_on_title_order")
      expect([ plan.(grid), plan.(all_books) ]).to all(satisfy { !_1.include?("TEMP B-TREE") })
    end

    it "formats the series position" do
      expect(build(:book, series_position: 2).series_position_label).to eq("2")
      expect(build(:book, series_position: 1.5).series_position_label).to eq("1.5")
      expect(build(:book, series_position: nil).series_position_label).to be_nil
    end
  end
end
