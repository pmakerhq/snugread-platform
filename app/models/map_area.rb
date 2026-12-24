# A neighbourhood of the library map: books that are about the same things (LibraryMap). Its position counts the places of
# the map from the top left, row by row. Everyone has the same map: it is drawn from what the books are about, never from
# what somebody has read.
# == Schema Information
#
# Table name: map_areas
#
#  id          :integer          not null, primary key
#  centre      :binary           not null
#  drawn_books :integer          default(0), not null
#  position    :integer          not null
#  subjects    :json             not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#
class MapArea < ApplicationRecord
  SUBJECTS = 2
  # A subject names an area when this share of its books have it, and it is this much more common there than elsewhere.
  SHARE = 0.25
  LIFT = 2
  FEWEST = 3
  # Shelf marks and years that catalogues put among the subjects.
  CODE = /\A[A-Z]{1,3}\d|\A\d/

  has_many :book_meanings, dependent: :nullify
  has_many :books, through: :book_meanings

  class << self
    # "The Lives and Opinions of Eminent Philosophers" without its subtitle.
    def short_title(book)
      return "" unless book

      (book.title.presence || File.basename(book.relative_path, ".*")).split(%r{\s*[/:;(]}).find(&:present?).to_s.truncate(48, separator: " ", omission: "…")
    end

    # Names the areas after what their books have in common and the others have not.
    def name_all
      subjects = BookTag.joins(:tag, book: :meaning).merge(Book.browsable).where.not(book_meanings: { map_area_id: nil })
                        .pluck("book_meanings.map_area_id", "book_tags.book_id", "tags.name").map { |area, book, name| [ area, book, subject(name) ] }.select(&:last).uniq
      everywhere = subjects.map(&:last).tally
      by_area = subjects.group_by(&:first)
      sizes = BookMeaning.where.not(map_area_id: nil).group(:map_area_id).count
      taken = Set.new
      find_each do |area|
        counts = (by_area[area.id] || []).map(&:last).tally
        area.update!(subjects: telling(counts, sizes[area.id].to_i, everywhere, sizes.values.sum).reject { taken.include?(it) }.first(SUBJECTS).each { taken << it })
      end
    end

    private

    # What a catalogue heading is about: "Love stories -- Fiction", "Fiction / Science Fiction / General".
    def subject(name)
      shelves = name.split(" / ")
      part = shelves[1] || shelves.first.to_s.split(/\s*(?:--|;)\s*/).first.to_s
      part = part.sub(/\s*\([^)]*\)\z/, "").strip
      part.upcase_first if part.present? && !part.match?(CODE)
    end

    def telling(counts, size, everywhere, total)
      scored = counts.filter_map do |subject, count|
        lift = count.fdiv(size) / everywhere[subject].fdiv(total)
        [ subject, count * Math.log(lift) ] if count >= FEWEST && count >= size * SHARE && lift >= LIFT
      end
      scored.sort_by { |subject, score| [ -score, subject ] }.map(&:first)
    end
  end

  def row = position / LibraryMap::COLUMNS
  def column = position % LibraryMap::COLUMNS

  # The book in the middle of it when its books have no subject in common.
  def name = subjects.any? ? subjects.join(" · ") : I18n.t("map.around", title: self.class.short_title(typical.first))

  # Its books, the most typical first.
  def typical = books.merge(Book.browsable).reorder("book_meanings.map_distance", "books.id")
end
