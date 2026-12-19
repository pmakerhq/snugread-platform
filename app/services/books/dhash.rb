module Books
  # 64-bit difference hash of an image, from a 32x32 grayscale thumbnail (shrunk to 9x8) decoded by libvips only.
  # Hashes are 16-char hex strings (no signed 64-bit overflow in SQLite). Evaluated dhash-vips:
  # a ~15-line PORO on the installed ruby-vips is enough and avoids another dependency.
  module Dhash
    UNIFORM_DEVIATION = 3

    Result = Data.define(:hash, :uniform)

    module_function

    def call(bytes)
      thumb = Vips::Image.thumbnail_buffer(bytes, 32, height: 32, size: :force).colourspace(:b_w).extract_band(0).copy_memory
      pixels = thumb.resize(9 / 32.0, vscale: 8 / 32.0).cast(:uchar).write_to_memory.bytes
      bits = (0...8).flat_map { |y| (0...8).map { |x| pixels[(y * 9) + x] > pixels[(y * 9) + x + 1] ? 1 : 0 } }
      Result.new(hash: format("%016x", bits.join.to_i(2)), uniform: thumb.deviate < UNIFORM_DEVIATION)
    end

    def distance(a, b) = (a.to_i(16) ^ b.to_i(16)).digits(2).sum
  end
end
