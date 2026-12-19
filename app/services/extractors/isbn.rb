module Extractors
  module Isbn
    module_function

    # Any ISBN-10 or ISBN-13 spelling ("urn:isbn:", hyphens, spaces) => ISBN-13 digits, or nil
    # when the text is not an ISBN with a valid checksum.
    def normalize(text)
      digits = text.to_s.sub(/\Aurn:isbn:/i, "").delete("- ").upcase
      case digits
      when /\A\d{13}\z/ then digits if checksum13(digits[0, 12]) == digits[12]
      when /\A\d{9}[\dX]\z/ then from10(digits)
      end
    end

    def from10(isbn10)
      total = isbn10.chars.each_with_index.sum { |char, i| (char == "X" ? 10 : char.to_i) * (10 - i) }
      return unless (total % 11).zero?

      body = "978#{isbn10[0, 9]}"
      body + checksum13(body)
    end

    def checksum13(body)
      ((10 - (body.chars.each_with_index.sum { |c, i| c.to_i * (i.even? ? 1 : 3) } % 10)) % 10).to_s
    end
  end
end
