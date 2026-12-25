# What search by meaning knows of a book: the vectors of what it is about, of its opening and of the sections somebody
# has read to their end (sections_read counts them, from the first). Text nobody has read is never sent to the model.
# Its place on the map is the neighbourhood it belongs to (LibraryMap) and how far it is from the middle of it.
#
# SearchIndexJob deletes it when the text or the metadata change; MeaningIndexJob computes it again.
# == Schema Information
#
# Table name: book_meanings
#
#  id            :integer          not null, primary key
#  embed_model   :string           not null
#  map_distance  :float
#  sections_read :integer          default(0), not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  book_id       :integer          not null
#  map_area_id   :integer
#
# Indexes
#
#  index_book_meanings_on_book_id      (book_id) UNIQUE
#  index_book_meanings_on_map_area_id  (map_area_id)
#
# Foreign Keys
#
#  book_id      (book_id => books.id) ON DELETE => cascade
#  map_area_id  (map_area_id => map_areas.id) ON DELETE => nullify
#
class BookMeaning < ApplicationRecord
  # A passage is about a page: shorter ones say too little, longer ones too many things at once.
  PASSAGE = 1_200
  # The end of a section shorter than this is not worth a vector.
  SHORT = 200

  belongs_to :book
  belongs_to :map_area, optional: true
  has_many :vectors, class_name: "MeaningVector", dependent: :delete_all

  # Those computed by the model in use: vectors of two models cannot be compared.
  scope :current, -> { where(embed_model: Embeddings.model) }

  class << self
    # Books still to be read for the first time, latest first.
    def missing = Book.browsable.where.not(search_indexed_at: nil).where.not(id: current.select(:book_id)).order(id: :desc)

    # How many books were read, out of how many.
    def progress
      total = Book.browsable.where.not(search_indexed_at: nil).count
      [ total - missing.count, total ]
    end

    # [ [ meaning, sections ] ] of the books somebody has read further than their vectors go. sections: how many the
    # reader who is furthest has read to their end; nobody else is ever shown more than they have read themselves.
    def behind
      unread = current.joins(:book).merge(Book.browsable).where("sections_read < (SELECT COUNT(*) FROM book_sections WHERE book_id = book_meanings.book_id)").includes(:book).index_by(&:book_id)
      readers = [ ReadingProgress, ReadStatus.read ].flat_map { |places| places.where(book_id: unread.keys).pluck(:book_id, :user_id) }.uniq
      users = User.where(id: readers.map(&:last)).index_by(&:id)
      readers.group_by(&:first).filter_map do |book_id, pairs|
        meaning = unread[book_id]
        sections = pairs.map { |_, user_id| Books::ReadText.new(book: meaning.book, user: users[user_id]).complete_sections }.max
        [ meaning, sections ] if sections > meaning.sections_read
      end
    end

    # What a book is about and how it begins, for several books in one call to the model.
    def describe(books)
      texts = books.flat_map { |book| [ [ book, { kind: "about" }, about(book) ], opening(book) ].compact }
      vectors = Embeddings.call(texts.map(&:last))
      transaction do
        where(book: books).delete_all # the vectors of another model go with it
        found = books.index_with { create!(book: it, embed_model: Embeddings.model) }
        MeaningVector.insert_all!(texts.zip(vectors).map { |(book, place, _), vector| { section: nil, text_offset: 0, characters: 0, **place, book_meaning_id: found[book].id, vector: } })
      end
    end

    private

    def about(book)
      [ book.title.presence || File.basename(book.relative_path, ".*"), book.authors.map(&:name).join(", "), book.series&.name,
        Extractors.plain_text(book.description), book.tags.map(&:name).join(", ") ].compact_blank.join("\n")
    end

    def opening(book)
      section, text_offset, text = Books::ReadText.opening(book)
      [ book, { kind: "opening", section:, text_offset:, characters: text.length }, text ] if text
    end
  end

  # Reads the next `limit` passages of the first `sections` sections. False once there is none left.
  def read_on(sections, limit:)
    return false if sections <= sections_read

    rows = book.sections.where(position: sections_read...sections).to_a
    body = BookSearchEntry.where(rowid: book_id).pick(:body).to_s
    known = vectors.passage.where(section: sections_read...sections).pluck(:text_offset).to_set
    passages = []
    done = sections_read
    rows.each do |row|
      left = passages_of(row, body).reject { known.include?(it[:text_offset]) }
      passages.concat(left.first(limit - passages.size))
      break if passages.size == limit

      done = row.position + 1
    end
    store(passages, body)
    update!(sections_read: done)
    true
  end

  private

  def passages_of(row, body)
    offset, text = Books::ReadText.story(row, body)
    passages = []
    at = 0
    while text && text.length - at >= SHORT
      characters = Books::Sentences.first(text[at, PASSAGE + 1], PASSAGE).delete_suffix("…").length
      passages << { kind: "passage", section: row.position, text_offset: offset + at, characters: }
      at += characters
    end
    passages
  end

  def store(passages, body)
    return if passages.empty?

    vectors = Embeddings.call(passages.map { body[it[:text_offset], it[:characters]] })
    MeaningVector.insert_all!(passages.zip(vectors).map { |passage, vector| { **passage, book_meaning_id: id, vector: } })
  end
end
