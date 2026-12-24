# One text of a book as a vector (Embeddings). The text itself stays where it is: `about` is the metadata, `opening` and
# `passage` point into the body of the search index. Who may see a passage is decided when it is read: Search::Meaning.
# == Schema Information
#
# Table name: meaning_vectors
#
#  id              :integer          not null, primary key
#  characters      :integer          default(0), not null
#  kind            :string           not null
#  section         :integer
#  text_offset     :integer          default(0), not null
#  vector          :binary           not null
#  book_meaning_id :integer          not null
#
# Indexes
#
#  idx_on_book_meaning_id_kind_text_offset_82dde662d5  (book_meaning_id,kind,text_offset) UNIQUE
#  index_meaning_vectors_on_kind                       (kind)
#
# Foreign Keys
#
#  book_meaning_id  (book_meaning_id => book_meanings.id) ON DELETE => cascade
#
class MeaningVector < ApplicationRecord
  belongs_to :book_meaning

  enum :kind, { about: "about", opening: "opening", passage: "passage" }, validate: true
end
