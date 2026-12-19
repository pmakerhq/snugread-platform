# Sort keys for titles, series and people. Pure string helpers, no database.
module SortName
  ARTICLE = /\A(?:(?:the|an?|les?|la|une?)\s+|l['’]\s*)/i

  module_function

  # "The Gate of Vale" => "Gate of Vale"; a title made of an article only is kept as is.
  def title(text)
    text = text.to_s.squish
    stripped = text.sub(ARTICLE, "")
    stripped.present? ? stripped : text
  end

  # "Jane Austen" => "Austen, Jane"; "Austen, Jane" and single words are kept.
  def person(name)
    name = name.to_s.squish
    return name if name.include?(",") || !name.include?(" ")

    first, last = name.rpartition(" ").then { |head, _, tail| [ head, tail ] }
    "#{last}, #{first}"
  end

  # "Austen, Jane" => "Jane Austen" (a single comma only; anything else is left alone).
  def display_person(name)
    last, first, extra = name.to_s.squish.split(/\s*,\s*/, 3)
    last.present? && first.present? && extra.nil? ? "#{first} #{last}" : name.to_s.squish
  end
end
