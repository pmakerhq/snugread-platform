# An audiobook found in a library folder by the scan: an M4B file, or a folder of MP3 files. Plain files like the books,
# only ever read. An admin attaches it to the book it reads aloud (docs/decisions/0012-book-and-audiobook.md).
#
# tracks: files in playing order, { path (in the library), size, duration }. Times are in seconds from the start of the
# whole audiobook, as if its files were one. chapters: { title, start }. places: where the audio is in the book as far as the chapters
# tell, [ [ time, share of the book ], ... ], both growing; the share is the reader's totalProgression.
# == Schema Information
#
# Table name: audiobooks
#
#  id            :integer          not null, primary key
#  author        :string
#  chapters      :json             not null
#  duration      :float
#  error_code    :string
#  fingerprint   :string(64)       not null
#  places        :json             not null
#  relative_path :string           not null
#  status        :string           default("pending"), not null
#  title         :string
#  tracks        :json             not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  book_id       :integer
#  library_id    :integer          not null
#
# Indexes
#
#  index_audiobooks_on_book_id                       (book_id) UNIQUE
#  index_audiobooks_on_library_id_and_relative_path  (library_id,relative_path) UNIQUE
#
# Foreign Keys
#
#  book_id     (book_id => books.id) ON DELETE => nullify
#  library_id  (library_id => libraries.id) ON DELETE => cascade
#
class Audiobook < ApplicationRecord
  CONTENT_TYPES = { ".m4b" => "audio/mp4", ".mp3" => "audio/mpeg" }.freeze

  belongs_to :library
  belongs_to :book, optional: true
  has_one :alignment, class_name: "AudiobookAlignment", dependent: :delete

  # failed: the files cannot be read (error_code). missing: they are gone from the disk, or not mounted.
  enum :status, { pending: "pending", ready: "ready", failed: "failed", missing: "missing" }, validate: true

  validates :relative_path, :fingerprint, presence: true
  validates :relative_path, uniqueness: { scope: :library_id }
  validates :book_id, uniqueness: true, allow_nil: true
  validate :book_has_flowing_text, if: :will_save_change_to_book_id?

  scope :attachable, -> { where(book_id: nil, status: %w[ pending ready ]) }

  # Title, author or folder, each word somewhere.
  scope :matching, ->(query) do
    query.to_s.split.first(8).reduce(all) do |scope, word|
      scope.where("COALESCE(title, '') || ' ' || COALESCE(author, '') || ' ' || relative_path LIKE ? ESCAPE '\\'", "%#{sanitize_sql_like(word)}%")
    end
  end

  # Those whose name or folder holds most of the words of the title of the book, best first.
  def self.likely_for(book, limit: 3)
    words = words_of(book.title)
    return [] if words.empty?

    people = words_of(book.authors.map(&:name).join(" "))
    attachable.pluck(:id, :title, :author, :relative_path).filter_map do |id, *texts|
      found = words_of(texts.join(" "))
      common = (words & found).size.fdiv(words.size)
      [ common + ((people & found).any? ? 1 : 0), id ] if common >= 0.6
    end.max(limit).then { |best| best.map(&:last).then { |ids| includes(:library).find(ids) } }
  end

  def self.words_of(text) = I18n.transliterate(text.to_s, locale: :en).downcase.scan(/[[:alnum:]]{2,}/).uniq
  private_class_method :words_of

  # The audio replaces the one the book had, if any. Its place in the book is worked out by AudiobookAnalysisJob.
  def attach!(book)
    transaction do
      self.class.where(book:).where.not(id:).find_each(&:detach!)
      alignment&.destroy!
      update!(book:, places: [])
      book.touch
    end
    AudiobookAnalysisJob.perform_later(self)
  end

  def detach!
    transaction do
      alignment&.destroy!
      book&.touch
      update!(book: nil, places: [])
    end
  end

  # Times were measured on a text that is no longer there.
  def forget_text
    AudiobookAlignment.where(audiobook_id: id).delete_all
    update_columns(places: [], updated_at: Time.current)
  end

  def name = title.presence || File.basename(relative_path, ".m4b")

  # Its place in the book is known, at least from the chapters.
  def playable? = ready? && places.any?

  # When each track starts.
  def track_starts
    tracks.each_with_object([]) { |track, starts| starts << (starts.empty? ? 0.0 : starts.last + tracks[starts.size - 1]["duration"].to_f) }
  end

  # Real path of a track, nil when the file is gone or resolves outside the library.
  def track_path(index)
    track = tracks[index] if index >= 0
    return unless track && !missing?

    root = Library.resolve(library.path)
    path = Library.resolve(root.join(track["path"]))
    path.to_s if path.file? && Library.inside?(path, root)
  end

  def content_type(index) = CONTENT_TYPES.fetch(File.extname(tracks[index]["path"]).downcase)

  # The sentences whose time is known, [ time, start, end ], and the places that agree with them.
  def sentences = alignment&.sentences || []

  def agreed_places
    return places if sentences.empty?

    known = sentences
    places.select do |time, place|
      after = known.bsearch_index { _1[0] > time } || known.size
      (after.zero? || known[after - 1][1] < place) && (after == known.size || known[after][1] > place)
    end
  end

  def error_reason
    I18n.t("audiobooks.errors.#{error_code}") if error_code
  end

  private

  def book_has_flowing_text
    errors.add(:book, :no_text) if book && !book.reflowable?
  end
end
