require "rails_helper"

RSpec.describe ReadableFileJob, :library_roots do
  let(:library) { create(:library) }
  let(:cache) { Pathname(Dir.mktmpdir("readable-cache")) }
  let(:source) { Pathname(library.path).join("comic.cbr") }
  let(:book) { create(:book, library:, relative_path: "comic.cbr", format: "cbr", status: "ready", checksum: Digest::SHA256.file(source).hexdigest) }

  before do
    build_cbr(source)
    allow(ReadableFile).to receive(:cache_root).and_return(cache.join("readable"))
    allow(Comics::Archive).to receive(:cache_root).and_return(cache.join("comics"))
  end

  after { FileUtils.rm_rf(cache) }

  def convert
    ReadableFile.request_for(book)
    described_class.perform_now(book.reload)
    ReadableFile.for(book)
  end

  it "writes the converted file in the cache only and never touches the book file", :aggregate_failures do
    before = [ source.binread, source.mtime ]
    file = convert

    expect(file).to be_ready
    expect(Digest::SHA256.file(file.path).hexdigest).to eq(file.checksum)
    expect(File.size(file.path)).to eq(file.file_size)
    expect([ source.binread, source.mtime ]).to eq(before)
    expect(Pathname(library.path).children).to eq([ source ])
    expect(cache.join("readable").children).to eq([ Pathname(file.path) ])
  end

  it "keeps the converted files under their cap, least recently read first, and never drops the new one", :aggregate_failures do
    stub_const("ENV", ENV.to_h.merge("SNUGREAD_READABLE_CACHE_MAX_MB" => "0"))
    readable = cache.join("readable").tap(&:mkpath)
    readable.join("1-old.cbz").write("old")
    running = readable.join("tmp-running").tap(&:mkpath)

    expect(convert).to be_ready
    expect(readable.children).to contain_exactly(running, Pathname(ReadableFile.for(book).path))
  end

  it "leaves no extracted pages behind, but keeps those of the web reader", :aggregate_failures do
    convert
    expect(cache.join("comics")).not_to exist

    Comics::Archive.new(book).page(1)
    FileUtils.rm(ReadableFile.for(book).path)
    convert
    expect(cache.join("comics", book.checksum)).to be_directory
  end

  it "keeps one converted file per book, even for identical sources", :aggregate_failures do
    twin = create(:book, library:, relative_path: "twin.cbr", format: "cbr", status: "ready", checksum: book.checksum)
    FileUtils.cp(source, twin.absolute_path)
    contents = %w[ first second ]
    allow(Comics::CbzWriter).to receive(:call) { |_, output| File.write(output, contents.shift) }

    [ book, twin ].each do |copy|
      ReadableFile.request_for(copy)
      described_class.perform_now(copy.reload)
    end

    [ book, twin ].map { ReadableFile.for(_1) }.each { |file| expect(Digest::SHA256.file(file.path).hexdigest).to eq(file.checksum) }
  end

  it "is asked for once while it runs, again once lost" do
    ReadableFile.request_for(book)
    expect { ReadableFile.request_for(book) }.not_to have_enqueued_job(described_class)

    ReadableFile.update_all(updated_at: 16.minutes.ago)
    expect { ReadableFile.request_for(book) }.to have_enqueued_job(described_class).once
  end

  it "is not converted again once the file is cleaned or the book changes, until asked", :aggregate_failures do
    checksum = convert.checksum
    FileUtils.rm(ReadableFile.for(book).path)
    expect(ReadableFile.for(book)).to be_not_converted
    expect(convert.checksum).to eq(checksum)

    book.update!(checksum: "b" * 64)
    expect(ReadableFile.for(book)).to have_attributes(status: "not_converted", source_checksum: "b" * 64)
  end

  it "records an unreadable file as failed, and tries again when asked", :aggregate_failures do
    good = source.binread
    source.binwrite(good.byteslice(0, 60))
    expect(convert).to have_attributes(status: "failed", error_code: "archive_unreadable", error_message: /corrupt/)

    source.binwrite(good)
    expect(convert).to be_ready
  end

  it "records an unexpected error without its details", :aggregate_failures do
    allow(Comics::CbzWriter).to receive(:call).and_raise(Errno::ENOSPC, "/private/path")

    expect(convert).to have_attributes(status: "failed", error_code: "conversion_failed", error_message: "The file cannot be converted.")
    expect(cache.join("readable").children).to be_empty
  end
end
