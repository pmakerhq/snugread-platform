require "rails_helper"

RSpec.describe ComicCacheCleanupJob do
  let(:root) { Pathname(Dir.mktmpdir("comics-cache")) }

  before { allow(Comics::Archive).to receive(:cache_root).and_return(root) }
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

  it "does nothing without a cache directory" do
    FileUtils.rm_rf(root)
    expect { described_class.perform_now }.not_to raise_error
  end
end
