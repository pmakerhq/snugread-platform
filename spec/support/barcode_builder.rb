# Draws an EAN-13 barcode (the back-cover ISBN of a book) with libvips: no scan of a real book committed.
module BarcodeBuilder
  L_CODES = %w[ 0001101 0011001 0010011 0111101 0100011 0110001 0101111 0111011 0110111 0001011 ].freeze
  PARITY = %w[ LLLLLL LLGLGG LLGGLG LLGGGL LGLLGG LGGLLG LGGGLL LGLGLG LGLGGL LGGLGL ].freeze

  # A white page (PNG) with the barcode of the 13 digits near its bottom.
  def barcode_page(digits, width: 600, height: 900)
    first, *rest = digits.chars.map(&:to_i)
    left = rest.first(6).each_with_index.map { |d, i| PARITY[first][i] == "L" ? L_CODES[d] : r_code(d).reverse }
    right = rest.last(6).map { r_code(_1) }
    modules = "0" * 10 + "101" + left.join + "01010" + right.join + "101" + "0" * 10
    row = modules.chars.flat_map { [ _1 == "1" ? 0 : 255 ] * 3 }.pack("C*")
    bars = Vips::Image.new_from_memory(row, row.bytesize, 1, 1, :uchar).embed(0, 0, row.bytesize, 150, extend: :copy)
    Vips::Image.black(width, height).new_from_image(255).cast(:uchar).insert(bars, (width - bars.width) / 2, height - 250)
               .copy(interpretation: :b_w).write_to_buffer(".png")
  end

  def r_code(digit) = L_CODES[digit].tr("01", "10")
end

RSpec.configure { |config| config.include BarcodeBuilder }
