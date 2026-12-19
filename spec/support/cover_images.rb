# A real (tiny) PNG cover, generated on the fly, for specs that attach covers.
module CoverImages
  def attach_cover(book, color: [ 180, 90, 60 ])
    png = Vips::Image.black(40, 60).new_from_image(color).write_to_buffer(".png")
    book.cover.attach(io: StringIO.new(png), filename: "cover.png", content_type: "image/png")
  end
end

RSpec.configure { |config| config.include CoverImages }
