# Where each section of a book starts and ends, in the reader's own measure: position and href are those of the
# web reader's locator (docs/decisions/0001-web-reader.md), start_fraction and end_fraction its totalProgression.
# A position maps to a section without opening the book. Written by SearchIndexJob with the search index, whose
# body holds the text: text_offset and characters point into it, so the text of a book is stored once.
# EPUB: one row per spine document. MOBI/AZW3: one per section of the reader. PDF: one per page. Books without
# text (comics, scans, DRM) have none.
#
# Features never read these rows for a user: Books::ReadText is the only way to the text of a book.
# == Schema Information
#
# Table name: book_sections
#
#  id             :integer          not null, primary key
#  characters     :integer          not null
#  end_fraction   :float            not null
#  href           :string           not null
#  position       :integer          not null
#  start_fraction :float            not null
#  text_offset    :integer          not null
#  title          :string
#  book_id        :integer          not null
#
# Indexes
#
#  index_book_sections_on_book_id_and_position  (book_id,position) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#
class BookSection < ApplicationRecord
  belongs_to :book

  # sections: hashes of position, href, title, size, text_offset and characters, in order. Call it in the
  # transaction that writes the body.
  def self.replace(book_id, sections)
    where(book_id:).delete_all
    total = sections.sum { _1[:size] }
    before = 0
    rows = sections.map do |section|
      start = before
      before += section[:size]
      section.except(:size).merge(book_id:, start_fraction: fraction(start, total), end_fraction: fraction(before, total))
    end
    rows.each_slice(1000) { insert_all!(_1) }
  end

  def self.fraction(size, total) = total.zero? ? 0.0 : size.fdiv(total)
  private_class_method :fraction
end
