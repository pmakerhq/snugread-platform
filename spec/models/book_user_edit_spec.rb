require "rails_helper"

RSpec.describe Book, "#assign_metadata as user", :library_roots do # rubocop:disable RSpec/SpecFilePathFormat
  subject(:book) { create(:book, library: create(:library), title: "Old", sort_title: "Old") }

  let(:form_class) { Books::MetadataForm }

  def edit(**params)
    form = form_class.new(book)
    form.assign_attributes(params)
    form.save
    book.reload
    form
  end

  describe "locking" do
    it "locks only the fields that changed and records the user source", :aggregate_failures do
      edit(title: "New", publisher: "Press")
      expect(book.locked_fields).to contain_exactly("title", "publisher")
      expect(book.metadata_sources).to include("title" => "user", "publisher" => "user")
      expect(book.sort_title).to eq("New")
    end

    it "locks nothing when the form is saved unchanged" do
      edit
      expect(book.locked_fields).to be_empty
    end

    it "treats clearing a field as an edit" do
      book.update!(publisher: "Press")
      edit(publisher: "")
      expect(book.publisher).to be_nil
      expect(book.locked_fields).to eq([ "publisher" ])
    end

    it "keeps a typed sort title and locks it, even when the title changes later", :aggregate_failures do
      edit(sort_title: "Zebra")
      edit(title: "Other")
      expect(book).to have_attributes(sort_title: "Zebra", title: "Other")
      expect(book.locked_fields).to include("sort_title", "title")
    end

    it "survives a rescan" do
      edit(title: "Mine")
      book.assign_metadata(Extractors::Result.new(title: "From file"), source: "file")
      expect(book.reload.title).to eq("Mine")
    end

    it "lets automatic sources update a field again once unlocked", :aggregate_failures do
      edit(title: "Mine")
      edit(unlock: [ "title" ])
      book.assign_metadata(Extractors::Result.new(title: "From file"), source: "file")
      expect(book.reload.title).to eq("From file")
      expect(book.locked_fields).not_to include("title")
    end
  end

  describe "authors, series and tags" do
    it "matches or creates authors by normalized name, never renaming the shared record", :aggregate_failures do
      shared = Author.for_name("Ann Writer")
      other = create(:book, library: book.library)
      other.book_authors.create!(author: shared, position: 0)

      form = form_class.new(book)
      form.authors = [ { name: "ann  WRITER", role: "author" }, { name: "Bob Translator", role: "trl" }, { name: "Bob Translator", role: "trl" } ]
      form.save

      expect(book.reload.authors.map(&:name)).to eq([ "Ann Writer", "Bob Translator" ])
      expect(shared.reload.name).to eq("Ann Writer")
      expect(book.locked_fields).to eq([ "authors" ])
    end

    it "sets series and tags, and removing the series clears its position", :aggregate_failures do
      edit(series_name: "Saga", series_position: "1,5", tag_list: "Sea, Ships, sea")
      expect(book.series.name).to eq("Saga")
      expect(book.series_position).to eq(1.5)
      expect(book.tags.map(&:name)).to contain_exactly("Sea", "Ships")

      edit(series_name: "")
      expect(book).to have_attributes(series: nil, series_position: nil)
    end

    it "marks the book as changed when a tag is removed, even with tags already locked" do
      edit(tag_list: "Sea, Ships")
      book.update_columns(updated_at: 1.hour.ago)

      edit(tag_list: "Sea")
      expect(book.reload.updated_at).to be_within(1.minute).of(Time.current)
    end

    it "keeps a tag that contains a comma when the tag field was not edited", :aggregate_failures do
      book.tags = [ Tag.for_name("Fiction, historical") ]

      edit(publisher: "Penguin", tag_list: form_class.new(book).tag_list)
      expect(book.tags.map(&:name)).to eq([ "Fiction, historical" ])
      expect(book.locked_fields).to eq([ "publisher" ])
    end
  end

  describe "validations" do
    it "rejects a bad ISBN checksum and keeps the stored ISBN-13 normalized", :aggregate_failures do
      expect(edit(isbn: "9780306406158").errors[:isbn]).to be_present
      expect(book.isbn).to be_nil
      edit(isbn: "0-306-40615-2")
      expect(book.isbn).to eq("9780306406157")
    end

    it "rejects an unknown language, a future date and a blank title", :aggregate_failures do
      expect(edit(language: "xx").errors[:language]).to be_present
      expect(edit(published_on: 1.day.from_now.to_date.iso8601).errors[:published_on]).to be_present
      expect(edit(title: "").errors[:title]).to be_present
      expect(book.reload.locked_fields).to be_empty
    end

    it "does not let an extractor language outside ISO 639-1 block another edit" do
      book.update!(language: "eng")
      expect(edit(publisher: "Press").errors).to be_empty
    end

    it "requires a series for a position" do
      book.series_position = 2
      expect(book).not_to be_valid(:user_edit)
      expect(book.errors[:series_position]).to be_present
    end
  end

  describe "layout changes" do
    it "enqueues BookOrganizeJob for a title change in a writable library only", :aggregate_failures do
      expect { edit(title: "New") }.to have_enqueued_job(BookOrganizeJob).with(book)

      external = create(:book, library: create(:library, kind: :external, path: external_root.to_s), title: "A", sort_title: "A")
      expect { form_class.new(external).tap { _1.title = "B" }.save }.not_to have_enqueued_job(BookOrganizeJob)
    end

    it "enqueues it for an author change alone" do
      form = form_class.new(book)
      form.authors = [ { name: "New Author", role: "author" } ]
      expect { form.save }.to have_enqueued_job(BookOrganizeJob).with(book)
    end

    it "does not enqueue for a failed book" do
      book.update_columns(status: "failed")
      expect { edit(title: "New") }.not_to have_enqueued_job(BookOrganizeJob)
    end
  end
end
