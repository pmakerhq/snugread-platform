require Rails.root.join("lib/snugread/sample_books")

# Generated book files for specs: offline, deterministic, nothing committed.
module SampleBooksHelpers
  def sample_books = Snugread::SampleBooks

  # Pretend the files were written a while ago so the scanner does not treat them as in-progress copies.
  def settle(*paths, age: 1.hour)
    time = age.ago.to_time
    paths.flatten.each { |path| File.utime(time, time, path) }
  end
end

RSpec.configure { |config| config.include SampleBooksHelpers }
