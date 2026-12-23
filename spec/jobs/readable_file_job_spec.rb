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
