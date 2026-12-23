require "zip"

# Builds small CBZ / CBR archives from generated PNG pages: nothing committed.
module ComicBuilder
  # A distinct tiny PNG per index.
  def comic_page(index, width: 20, height: 30)
    Vips::Image.black(width, height).new_from_image([ (index * 37) % 256, (index * 91) % 256, 120 ]).copy(interpretation: :srgb).write_to_buffer(".png")
  end

  # A textured (non-uniform) PNG page, identical for the same seed and unrelated for another one.
  def textured_page(seed, color: nil)
    noise = Vips::Image.new_from_memory(Random.new(seed).bytes(32 * 32), 32, 32, 1, :uchar)
    (color ? noise.invert : noise).resize(2, kernel: :nearest).write_to_buffer(".png")
  end

  def blank_page(level = 255) = Vips::Image.black(40, 60).new_from_image(level).cast(:uchar).copy(interpretation: :b_w).write_to_buffer(".png")

  # entries: "name" => bytes; the default is three pages page1..page3.png.
  def comic_entries(info: nil, entries: nil)
    entries ||= { "page1.png" => comic_page(1), "page2.png" => comic_page(2), "page3.png" => comic_page(3) }
    info ? { "ComicInfo.xml" => info }.merge(entries) : entries
  end

  def build_cbz(path, **options)
    FileUtils.mkdir_p(File.dirname(path))
    Zip::OutputStream.open(path.to_s) do |zip|
      comic_entries(**options).each do |name, bytes|
        zip.put_next_entry(name)
        zip.write bytes
      end
    end
    path.to_s
  end

  def build_cbr(path, encrypted: false, volume: false, **options)
    Snugread::SampleBooks.rar(path, comic_entries(**options).to_a, encrypted:, volume:).to_s
  end

  def comic_info(body) = %(<?xml version="1.0"?><ComicInfo xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">#{body}</ComicInfo>)
end

RSpec.configure { |config| config.include ComicBuilder }
