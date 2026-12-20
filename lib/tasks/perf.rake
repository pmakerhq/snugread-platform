# Page speed on a large library, measured in-process. Not run in CI. Production-like run on its own
# database file, leaving your data alone:
#
#   export RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 DATABASE_URL=sqlite3:storage/perf.sqlite3 PERF_FORCE=1
#   bin/rails db:prepare perf:seed perf:pages
#
# BOOKS (default 10000) sets the library size, BODY_WORDS (default 600) the indexed text per book, RUNS
# (default 30) the requests per page, SLOW_MS (default 20) the threshold of the slow query list.
namespace :perf do
  PERF_EMAIL = "perf@example.com".freeze

  desc "Fill the database with a generated library of BOOKS books (development, or PERF_FORCE=1)"
  task seed: :environment do
    abort "perf:seed writes thousands of rows: development only, or set PERF_FORCE=1" unless Rails.env.development? || ENV["PERF_FORCE"] == "1"

    books = ENV.fetch("BOOKS", 10_000).to_i
    body_words = ENV.fetch("BODY_WORDS", 600).to_i # full-text words per book; a novel is about 100,000
    random = Random.new(42)
    words = %w[ night river garden house winter shadow light stone queen king sea glass iron silver forest storm
                fire letter journey island secret empire mountain bridge return city song dream heart road ]
    phrase = ->(n) { Array.new(n) { words.sample(random:) }.join(" ") }
    now = Time.current

    user = User.find_by(email_address: PERF_EMAIL) ||
           User.create!(email_address: PERF_EMAIL, password: "perf-password-123", role: "admin", onboarded_at: now)
    library = Library.find_by(name: "Perf library") || Library.create!(name: "Perf library", kind: :managed)

    names = ->(count, &block) { Array.new(count) { |i| block.(i) }.uniq }
    author_names = names.(books * 3 / 10) { |i| "#{phrase.(1).capitalize} #{%w[ Martin Durand Smith Lee Rossi Weber ].sample(random:)} #{i}" }
    series_names = names.(books * 8 / 100) { |i| "#{phrase.(2).titleize} #{i}" }
    tag_names = names.(300) { |i| "#{phrase.(1)} #{i}" }
    Author.insert_all(author_names.map { { name: _1, sort_name: SortName.person(_1), normalized_name: Author.normalize(_1) } })
    Series.insert_all(series_names.map { { name: _1, sort_name: SortName.title(_1), normalized_name: Series.normalize(_1) } })
    Tag.insert_all(tag_names.map { { name: _1, normalized_name: Tag.normalize(_1) } })
    author_ids = Author.pluck(:id)
    series_ids = Series.pluck(:id)
    tag_ids = Tag.pluck(:id)

    formats = %w[ epub epub epub epub pdf pdf cbz cbr mobi azw3 ]
    books.times.each_slice(1000) do |slice|
      rows = slice.map do |i|
        title = "#{phrase.(random.rand(1..4)).capitalize} #{i}"
        format = formats.sample(random:)
        in_series = random.rand < 0.4
        { library_id: library.id, relative_path: "perf/#{i}.#{format}", format:, file_size: random.rand(100_000..80_000_000),
          file_mtime: now, checksum: Digest::SHA256.hexdigest("perf-#{i}"), status: random.rand < 0.97 ? "ready" : "failed",
          title:, sort_title: SortName.title(title), language: %w[ en en en fr de ].sample(random:), description: phrase.(40),
          word_count: random.rand(20_000..200_000), estimated_reading_minutes: random.rand(30..900),
          series_id: (series_ids.sample(random:) if in_series), series_position: (random.rand(1..20) if in_series),
          analyzed_at: now, created_at: now - random.rand(0..700).days, updated_at: now - random.rand(0..700).days }
      end
      ids = Book.insert_all(rows, returning: %w[ id ]).rows.flatten
      BookAuthor.insert_all(ids.flat_map { |id| author_ids.sample(random.rand < 0.1 ? 2 : 1, random:).each_with_index.map { |author_id, position| { book_id: id, author_id:, position: } } })
      BookTag.insert_all(ids.flat_map { |id| tag_ids.sample(random.rand(0..3), random:).map { { book_id: id, tag_id: _1 } } })
      blobs = ids.select { random.rand < 0.8 }.map do |id|
        { key: "perf-cover-#{id}", filename: "cover.jpg", content_type: "image/jpeg", metadata: { identified: true, analyzed: true, width: 600, height: 900 }.to_json,
          service_name: ActiveStorage::Blob.service.name, byte_size: 50_000, checksum: "perf", created_at: now }
      end
      blob_ids = ActiveStorage::Blob.insert_all(blobs, returning: %w[ id key ]).rows
      ActiveStorage::Attachment.insert_all(blob_ids.map { |blob_id, key| { name: "cover", record_type: "Book", record_id: key.split("-").last.to_i, blob_id:, created_at: now } })
      ids.zip(rows) { |id, row| BookSearchEntry.replace(id, { "title" => row[:title], "authors" => "", "series" => nil, "description" => row[:description], "subjects" => "" }, body: phrase.(body_words)) }
      read = ids.select { random.rand < 0.3 }
      ReadStatus.insert_all(read.map { { user_id: user.id, book_id: _1, status: random.rand(0..2) } })
      ReadingProgress.insert_all(read.map { { user_id: user.id, book_id: _1, locator: { "locations" => { "progression" => 0.5 } }, percentage: random.rand.round(4) } })
      print "."
    end
    puts "\n#{Book.count} books, #{Author.count} authors, #{Series.count} series, #{Tag.count} tags"
  end

  desc "Time the main pages (RUNS requests each) on the seeded library and print p50/p95/max"
  task pages: :environment do
    user = User.find_by!(email_address: PERF_EMAIL)
    library = Library.find_by!(name: "Perf library")
    book = library.books.browsable.where.not(series_id: nil).first
    author = book.authors.first
    _, token = ApiToken.generate(user:, name: "perf")
    runs = ENV.fetch("RUNS", 30).to_i
    since = 30.days.ago.utc.iso8601

    pages = {
      "library grid" => "/libraries/#{library.slug}",
      "library grid, sort author" => "/libraries/#{library.slug}?sort=author",
      "library grid, page 100" => "/libraries/#{library.slug}?page=100",
      "library grid, status reading" => "/libraries/#{library.slug}?status=reading",
      "books, sort series" => "/books?sort=series",
      "books, sort added" => "/books?sort=added",
      "books, sort reading time" => "/books?sort=reading_time",
      "books, epub + fr + long" => "/books?formats[]=epub&language=fr&length=long",
      "books, has cover, not read" => "/books?has_cover=1&status=none",
      "books, by author" => "/books?author_id=#{author.id}",
      "search, common word" => "/search?q=night",
      "search, two words" => "/search?q=river+garden",
      "search, prefix" => "/search?q=gard",
      "search, author" => "/search?q=#{CGI.escape(author.name.split.first)}",
      "search, no match" => "/search?q=zzzzzz",
      "book page" => "/books/#{book.id}",
      "series page" => "/series/#{book.series_id}",
      "series index" => "/series",
      "author page" => "/authors/#{author.id}",
      "authors index" => "/authors",
      "my books" => "/my_books",
      "API books" => [ "/api/v1/books", token ],
      "API books, per_page 100" => [ "/api/v1/books?per_page=100", token ],
      "API books, updated_since" => [ "/api/v1/books?updated_since=#{since}", token ]
    }

    ActionController::Base.allow_forgery_protection = false
    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.host! "localhost"
    session.post "/session", params: { email_address: PERF_EMAIL, password: "perf-password-123" }
    browser = { "User-Agent" => "Mozilla/5.0 (Macintosh) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0 Safari/537.36" }

    slow = []
    slow_ms = ENV.fetch("SLOW_MS", 20).to_f
    puts format("%-30s %6s %8s %8s %8s %8s", "page", "status", "p50 ms", "p95 ms", "max ms", "queries")
    pages.each do |name, (path, bearer)|
      headers = bearer ? { "Authorization" => "Bearer #{bearer}" } : browser
      times = []
      queries = 0
      counter = lambda do |event|
        next if event.payload[:name] == "SCHEMA" || event.payload[:cached]

        queries += 1
        slow << [ event.duration, name, event.payload[:sql] ] if event.duration > slow_ms
      end
      (runs + 1).times do |i| # the first request warms caches and is not counted
        queries = 0
        Rails.cache.clear if path.start_with?("/search") # its rate limit (60 a minute) would answer 429
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { session.get(path, headers:) }
        times << (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000 if i.positive?
      end
      sorted = times.sort
      puts format("%-30s %6d %8.1f %8.1f %8.1f %8d", name, session.response.status, sorted[sorted.size / 2], sorted[(sorted.size * 0.95).ceil - 1], sorted.last, queries)
    end
    puts "\nQueries over #{slow_ms} ms (SLOW_MS), slowest first:" if slow.any?
    slow.sort_by { -_1.first }.uniq { _1.last }.first(10).each { |ms, page, sql| puts format("%7.1f ms  %s  %s", ms, page, sql.squish.truncate(300)) }
  end
end
