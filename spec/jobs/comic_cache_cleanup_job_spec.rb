require "rails_helper"

RSpec.describe ComicCacheCleanupJob do
  let(:root) { Pathname(Dir.mktmpdir("comics-cache")) }

  before do
    allow(Comics::Archive).to receive(:cache_root).and_return(root)
    allow(ReadableFile).to receive(:cache_root).and_return(root.join("readable"))
  end

  after { FileUtils.rm_rf(root) }

  def cache_dir(name, age:, bytes: 10)
    root.join(name).tap do |dir|
      FileUtils.mkdir_p(dir)
      dir.join("page1.png").binwrite("x" * bytes)
      FileUtils.touch(root.join("#{name}.lock"))
      File.utime(age.ago.to_time, age.ago.to_time, dir)
    end
  end

  it "deletes directories not read for 7 days and keeps recent ones" do
    old = cache_dir("old", age: 8.days)
    recent = cache_dir("recent", age: 1.day)

    described_class.perform_now

    expect(old).not_to exist
    expect(root.join("old.lock")).not_to exist
    expect(recent).to exist
  end

  it "enforces the size cap, oldest first" do
    stub_const("ENV", ENV.to_h.merge("SNUGREAD_COMIC_CACHE_MAX_MB" => "1"))
    older = cache_dir("older", age: 2.days, bytes: 700_000)
    newer = cache_dir("newer", age: 1.day, bytes: 700_000)

    described_class.perform_now

    expect(older).not_to exist
    expect(newer).to exist
  end

  it "leaves the folder of a running extraction alone, until it is stale", :aggregate_failures do
    stub_const("ENV", ENV.to_h.merge("SNUGREAD_COMIC_CACHE_MAX_MB" => "0"))
    running = cache_dir("a.tmp-42", age: 1.minute)
    crashed = cache_dir("b.tmp-43", age: 8.days)

    described_class.perform_now

    expect(running).to exist
    expect(crashed).not_to exist
  end

  it "does nothing without a cache directory" do
    FileUtils.rm_rf(root)
    expect { described_class.perform_now }.not_to raise_error
  end

  it "applies the same rules to converted files, with their own cap", :aggregate_failures do
    stub_const("ENV", ENV.to_h.merge("SNUGREAD_READABLE_CACHE_MAX_MB" => "1"))
    ages = { "old.epub" => 8.days, "older.cbz" => 2.days, "newer.epub" => 1.day }
    ages.each do |name, age|
      path = ReadableFile.cache_root.tap(&:mkpath).join(name)
      path.binwrite("x" * 700_000)
      File.utime(age.ago.to_time, age.ago.to_time, path)
    end

    described_class.perform_now

    expect(ReadableFile.cache_root.children.map { _1.basename.to_s }).to eq([ "newer.epub" ])
  end
end
