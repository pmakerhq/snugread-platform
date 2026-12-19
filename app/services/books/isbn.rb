module Books
  # ISBN-10 / ISBN-13 checksum validation. A valid one comes back as a bare ISBN-13 (the stored form).
  module Isbn
    module_function

    def normalize(text)
      digits = text.to_s.upcase.delete("- ")
      case digits
      when /\A\d{13}\z/ then digits if checksum13(digits.first(12)) == digits.last
      when /\A\d{9}[\dX]\z/ then (isbn13 = "978#{digits.first(9)}") && (isbn13 + checksum13(isbn13)) if valid10?(digits)
      end
    end

    def checksum13(twelve)
      ((10 - twelve.chars.each_with_index.sum { |c, i| c.to_i * (i.even? ? 1 : 3) } % 10) % 10).to_s
    end

    def valid10?(digits)
      digits.chars.each_with_index.sum { |c, i| (c == "X" ? 10 : c.to_i) * (10 - i) } % 11 == 0
    end
  end
end
