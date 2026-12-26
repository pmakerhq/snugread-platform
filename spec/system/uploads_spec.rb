require "rails_helper"

RSpec.describe "Uploads", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:dir) { Pathname(Dir.mktmpdir("snugread-upload")) }

  before do
    sample_books.epub(dir.join("first.epub"), title: "First", author: "Jane Doe")
    sample_books.epub(dir.join("second.epub"), title: "Second", author: "Jane Doe")
    user = create(:user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_button?("account_menu_button")
  end

  after { FileUtils.rm_rf(dir) }

  it "uploads two books and reports a duplicate on the second attempt" do
    visit new_library_upload_path(library)
    attach_file "files[]", [ dir.join("first.epub").to_s, dir.join("second.epub").to_s ], make_visible: true

    within("#uploads") do
      expect(page).to have_css(".sr-upload--done", count: 2)
      expect(page).to have_content("first.epub").and have_content("second.epub")
    end

    attach_file "files[]", dir.join("first.epub").to_s, make_visible: true
    expect(page).to have_css(".sr-upload--duplicate", text: "Already in Novels: first")
    expect(library.books.count).to eq(2)
  end

  it "sends a file in several chunks and resumes after a failed one" do
    stub_const("ResumableUpload::CHUNK_SIZE", 500)
    failed = false
    allow_any_instance_of(ResumableUpload).to receive(:upload_data!).and_wrap_original do |original, *args| # rubocop:disable RSpec/AnyInstance
      next original.call(*args) if failed || args.last.offset.zero?

      failed = true
      original.receiver.send(:error!, 503, "try again")
    end
    visit new_library_upload_path(library)
    attach_file "files[]", dir.join("first.epub").to_s, make_visible: true

    expect(page).to have_css(".sr-upload--done", text: "first.epub", wait: 15)
    expect(failed).to be(true)
    expect(library.books.sole.checksum).to eq(Digest::SHA256.file(dir.join("first.epub")).hexdigest)
  end

  it "sends the next files while the server adds the first ones" do
    names = (1..5).map { |n| dir.join("book#{n}.epub").to_s.tap { |path| sample_books.epub(path, title: "Book #{n}", author: "Jane Doe") } }
    received = Queue.new
    allow_any_instance_of(ResumableUpload).to receive(:finish_upload!).and_wrap_original { |original, *args| original.call(*args).tap { received << true } } # rubocop:disable RSpec/AnyInstance
    all_received = nil
    allow(ResumableUpload).to receive(:take).and_wrap_original do |original, *args, **options, &block|
      all_received = 50.times.any? { received.size == 5 || (sleep(0.1) && false) } if all_received.nil?
      original.call(*args, **options, &block)
    end
    visit new_library_upload_path(library)
    attach_file "files[]", names, make_visible: true

    expect(page).to have_css(".sr-upload--done", count: 5, wait: 15)
    expect(all_received).to be(true)
  end

  it "asks again when the answer to an added file is lost" do
    failed = false
    allow_any_instance_of(UploadsController).to receive(:create).and_wrap_original do |original, *args| # rubocop:disable RSpec/AnyInstance
      next original.call(*args) if failed

      failed = true
      original.receiver.head :bad_gateway
    end
    visit new_library_upload_path(library)
    attach_file "files[]", dir.join("first.epub").to_s, make_visible: true

    expect(page).to have_css(".sr-upload--done", text: "first.epub", wait: 15)
    expect(failed).to be(true)
  end

  it "waits out the upload rate limit instead of failing the file" do
    limited = true
    allow_any_instance_of(UploadsController).to receive(:create).and_wrap_original do |original, *args| # rubocop:disable RSpec/AnyInstance
      next original.call(*args) unless limited

      limited = false
      original.receiver.head :too_many_requests
    end
    visit new_library_upload_path(library)
    attach_file "files[]", dir.join("first.epub").to_s, make_visible: true

    expect(page).to have_css(".sr-upload--done", text: "first.epub", wait: 15)
    expect(library.books.count).to eq(1)
  end
end
