namespace :dev do
  def sample_library!
    abort "dev tasks are not available in production" if Rails.env.production?

    Library.find_by(name: "Sample library") || Library.create!(name: "Sample library", kind: :managed)
  end

  desc "Fill the dev library 'Sample library' with ~40 generated books (EPUB, PDF, CBZ, stubs, one corrupt file) and scan it"
  task sample_library: :environment do
    require Rails.root.join("lib/snugread/sample_books")
    library = sample_library!
    paths = Snugread::SampleBooks.populate(library.path)
    LibraryScanJob.perform_now(library)
    puts "Generated #{paths.size} books in #{library.path}: #{library.books.group(:status).count}"
  end

  desc "Download ~20 public-domain books into the dev library 'Sample library' (LARGE=1 adds a 295 MB comic)"
  task download_samples: :environment do
    require Rails.root.join("lib/snugread/sample_downloads")
    library = sample_library!
    Snugread::SampleDownloads.download(library.path, include_large: ENV["LARGE"] == "1")
    LibraryScanJob.perform_now(library)
    puts "Library now has #{library.books.count} books"
  end
end
