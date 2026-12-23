require "rails_helper"

# Every list that carries books sends the payload of api/v1/books/_book and loads what it reads up front.
RSpec.describe "API v1 lists of books", :backup_root, :library_roots do # rubocop:disable RSpec/MultipleMemoizedHelpers -- one row of each kind
  let(:user) { create(:user, :admin) }
  let(:headers) { { "Authorization" => "Bearer #{ApiToken.generate(user: user, name: "spec").last}" } }
  let(:library) { create(:library) }
  let(:series) { Series.create!(name: "Saga") }
  let(:author) { Author.for_name("Ada Lovelace") }
  let(:paths) do
    since = 1.hour.ago.iso8601
    [ "/api/v1/books", "/api/v1/books?updated_since=#{since}", "/api/v1/books/filter", "/api/v1/series/#{series.id}/books",
      "/api/v1/authors/#{author.id}/books", "/api/v1/shelves/recently_added/books", "/api/v1/duplicate_groups", "/api/v1/reviews",
      "/api/v1/problem_files", "/api/v1/stats/books", "/api/v1/series", "/api/v1/authors", "/api/v1/collections", "/api/v1/reading_lists",
      "/api/v1/epub_repairs", "/api/v1/admin/trash" ]
  end

  def add_book(name, **attributes)
    create(:book, library: library, status: "ready", relative_path: "#{name}.cbr", format: "cbr", series: series, series_position: 1, **attributes).tap do |book|
      book.book_authors.create!(author: author, role: "author")
      book.book_authors.create!(author: Author.for_name("Author of #{name}"), role: "editor", position: 1)
      book.tags << Tag.for_name("Tag of #{name}")
      book.cover.attach(io: StringIO.new(EpubBuilder::PNG), filename: "cover.png", content_type: "image/png")
    end
  end

  # One more row, with its own associations, in each list.
  def add_to_every_list(number)
    checksum = number.to_s * 64
    book = add_book("book #{number}", checksum: checksum, ai_suggestion: { "title" => "Better", "confidence" => "medium" })
    add_book("copy #{number}", checksum: checksum)
    DuplicateGroup.create!(kind: :same_file, match_key: checksum)
    add_book("broken #{number}", status: "failed")
    create(:reading_session, user: user, book: book)
    create(:epub_repair, book: book)
    create(:collection, user: user, name: "Collection #{number}").add(book)
    create(:reading_list, user: user, name: "List #{number}").add(book)
    removed = add_book("removed #{number}", status: "missing", removed_at: Time.current)
    FileBackup.create!(book: removed, reason: "removed", original_path: removed.absolute_path, backup_path: backup_root.join(number.to_s).to_s, file_size: 1, checksum: checksum)
  end

  def queries_for(path)
    queries = []
    counter = ->(*, payload) { queries << payload[:sql] unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get path, headers: headers }
    expect(response).to have_http_status(:ok), "#{path}: #{response.body}"
    queries.size
  end

  it "run the same number of queries whatever the number of rows", :aggregate_failures do
    add_to_every_list(1)
    paths.each { |path| get path, headers: headers } # warms the schema and the token's last use
    few = paths.index_with { |path| [ queries_for(path), response.parsed_body["data"].size ] }
    [ 2, 3 ].each { |number| add_to_every_list(number) }

    paths.without("/api/v1/series").each do |path|
      expect(queries_for(path)).to eq(few[path].first), path
      expect(response.parsed_body["data"].size).to be > few[path].last, path
    end
  end

  it "send the same book everywhere", :aggregate_failures do
    add_to_every_list(1)
    fields = Book.browsable.to_h do |book|
      get "/api/v1/books/#{book.id}", headers: headers
      [ book.id, response.parsed_body ]
    end
    paths.first(8).each do |path|
      get path, headers: headers
      books = response.parsed_body["data"].flat_map { |row| row["books"]&.pluck("book") || row["book"] || row }
      books = books.select { |book| fields.key?(book["id"]) }
      expect(books).to be_present, path
      expect(books).to all(satisfy { |book| book == fields[book["id"]] }), path
    end
  end
end
