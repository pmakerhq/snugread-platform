require "rails_helper"

RSpec.describe Comics::Archive, :library_roots do
  let(:library) { create(:library) }
  let(:root) { Pathname(library.path) }
  let(:cache) { Pathname(Dir.mktmpdir("comics-cache")) }

  before { allow(described_class).to receive(:cache_root).and_return(cache) }
  after { FileUtils.rm_rf(cache) }

  def archive(path, format: "cbz")
    described_class.new(create(:book, library:, relative_path: File.basename(path), format:, status: "ready", checksum: SecureRandom.hex(32)))
  end

  it "orders pages naturally, in nested folders too, and skips junk" do
    entries = { "Chapter 1/page10.png" => comic_page(10), "Chapter 1/page2.png" => comic_page(2), "__MACOSX/Chapter 1/page1.png" => "x",
                ".hidden.png" => "x", "Thumbs.db" => "x", "notes.txt" => "x" }
    path = build_cbz(root.join("a.cbz"), entries:)

    expect(archive(path).pages.pluck(:name)).to eq([ "Chapter 1/page2.png", "Chapter 1/page10.png" ])
  end

  it "reads one page and rejects numbers out of range" do
    book = archive(build_cbz(root.join("a.cbz")))

    expect(book.page(2)).to eq(comic_page(2))
    expect { book.page(4) }.to raise_error(described_class::PageNotFound)
    expect { book.page(0) }.to raise_error(described_class::PageNotFound)
  end

  it "reads pages whose names have an accent in an old code page" do
    book = archive(build_cbz(root.join("a.cbz"), entries: { "Pok\x82mon/page1.png".b => comic_page(1) }))

    expect(book.page(1)).to eq(comic_page(1))
    expect(book.pages.sole).to include(width: be_positive, height: be_positive)
  end

  it "detects the archive type by content, not by extension" do
    zip_as_cbr = build_cbz(root.join("zip.cbr"))
    rar_as_cbz = build_cbr(root.join("rar.cbz"))

    expect(archive(zip_as_cbr, format: "cbr").page(1)).to eq(comic_page(1))
    expect(archive(rar_as_cbz, format: "cbz").page(1)).to eq(comic_page(1))
  end

  it "gives the size of every page as a browser shows it, past the 300th too" do
    turned = Vips::Image.black(30, 20).copy(interpretation: :srgb).mutate { _1.set_type!(GObject::GINT_TYPE, "orientation", 6) }.write_to_buffer(".jpg")
    entries = (1..301).to_h { [ format("p%03d.png", _1), comic_page(_1) ] }.merge("q1.jpg" => turned, "q2.png" => "broken")
    pages = archive(build_cbz(root.join("a.cbz"), entries:)).pages

    expect(pages.last(3).map { _1.values_at(:width, :height) }).to eq([ [ 20, 30 ], [ 20, 30 ], [ nil, nil ] ])
  end

  it "reads the size from the header only, and the whole image when the header is not enough" do
    page = textured_page(1)
    path = build_cbz(root.join("a.cbz"), entries: { "p1.png" => page })
    stub_const("#{described_class}::HEADER_BYTES", 10)

    expect(archive(path).pages.first).to include(width: 64, height: 64)
  end

  it "gives the size of the pages of a CBR" do
    expect(archive(build_cbr(root.join("a.cbr")), format: "cbr").pages).to all(include(width: 20, height: 30))
  end

  it "refuses an entry above the size limit" do
    stub_const("Extractors::ComicArchive::MAX_ENTRY_BYTES", 10)
    path = build_cbz(root.join("big.cbz"))

    expect { archive(path).pages }.to raise_error(Extractors::UnreadableFile)
  end

  it "raises for an archive without images" do
    path = build_cbz(root.join("empty.cbz"), entries: { "readme.txt" => "hi" })

    expect { archive(path).count }.to raise_error(Extractors::UnreadableFile, /no image/)
  end

  it "raises for an encrypted CBR" do
    path = build_cbr(root.join("locked.cbr"), encrypted: true)

    expect { archive(path, format: "cbr").count }.to raise_error(Extractors::DrmProtected)
  end

  it "extracts a CBR once under its checksum and leaves no temporary directory" do
    book = archive(build_cbr(root.join("a.cbr")), format: "cbr")

    expect(book.page(1)).to eq(comic_page(1))
    expect(book.page(3)).to eq(comic_page(3))
    expect(cache.children.map { _1.basename.to_s }).to contain_exactly(book.instance_variable_get(:@book).checksum, "#{book.instance_variable_get(:@book).checksum}.lock")
  end

  it "removes the temporary directory when extraction fails" do
    book = archive(build_cbr(root.join("a.cbr")), format: "cbr")
    allow(Open3).to receive(:popen3).and_call_original
    allow(Open3).to receive(:popen3).with("bsdtar", "-xf", any_args).and_raise(Errno::ENOSPC)

    expect { book.page(1) }.to raise_error(Errno::ENOSPC)
    expect(cache.children.reject { _1.extname == ".lock" }).to be_empty
  end

  it "lists a CBR once, whatever the number of page requests" do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    path = build_cbr(root.join("a.cbr"))
    first = archive(path, format: "cbr")
    book = first.instance_variable_get(:@book)
    allow(Open3).to receive(:popen3).and_call_original

    [ first, described_class.new(book), described_class.new(book) ].each { |instance| instance.page(2) }

    expect(Open3).to have_received(:popen3).with("bsdtar", "-tf", any_args).once
  end
end
