# Books flagged as the same file (checksum) or the same book (ISBN, or title key). Members are
# never stored: they are looked up from match_key, so membership follows books as they come and go.
# Resolving a group only records a decision; no book or file is ever touched, except by keep_only!.
# == Schema Information
#
# Table name: duplicate_groups
#
#  id             :integer          not null, primary key
#  kind           :integer          not null
#  match_key      :string           not null
#  resolution     :integer          default("open"), not null
#  resolved_at    :datetime
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  kept_book_id   :integer
#  resolved_by_id :integer
#
# Indexes
#
#  index_duplicate_groups_on_kept_book_id        (kept_book_id)
#  index_duplicate_groups_on_kind_and_match_key  (kind,match_key) UNIQUE
#  index_duplicate_groups_on_resolution          (resolution)
#  index_duplicate_groups_on_resolved_by_id      (resolved_by_id)
#
# Foreign Keys
#
#  kept_book_id    (kept_book_id => books.id) ON DELETE => nullify
#  resolved_by_id  (resolved_by_id => users.id) ON DELETE => nullify
#
class DuplicateGroup < ApplicationRecord
  belongs_to :kept_book, class_name: "Book", optional: true
  belongs_to :resolved_by, class_name: "User", optional: true

  enum :kind, { same_file: 0, same_book: 1 }, validate: true
  enum :resolution, { open: 0, kept: 1, ignored: 2 }, validate: true, prefix: :resolution

  # Uniqueness is enforced by the [kind, match_key] index so concurrent jobs can use create_or_find_by.
  validates :match_key, presence: true

  after_commit { Attention.changed }

  ISBN_PREFIX = "isbn:".freeze

  class << self
    # Match keys of a book, as stored in match_key, with the kind they belong to.
    def keys_for(book)
      keys = [ [ :same_file, book.checksum ] ]
      keys << [ :same_book, "#{ISBN_PREFIX}#{book.isbn}" ] if book.isbn.present?
      keys << [ :same_book, book.duplicate_key ] if book.duplicate_key.present?
      keys.reject { |_, key| key.blank? }
    end

    # Books of several groups, by group id, with one query per kind of match. `books` adds what to preload.
    def books_by_group(groups, books = Book.all)
      groups.group_by { |group| group.match.first }.flat_map { |column, alike|
        members = books.where(removed_at: nil, column => alike.map { |group| group.match.last }).order(:id).group_by(&column)
        alike.map { |group| [ group.id, members.fetch(group.match.last, []) ] }
      }.to_h
    end

    # Destroys groups left with fewer than two live members. Limited to match_keys when given.
    def prune!(match_keys = nil)
      scope = match_keys ? where(match_key: match_keys) : all
      scope.find_each { |group| group.destroy unless group.viable? }
    end
  end

  def books
    column, value = match
    Book.where(removed_at: nil, column => value)
  end

  # The column of books its members share, and its value.
  def match = [ same_file? ? :checksum : (isbn? ? :isbn : :duplicate_key), match_key.delete_prefix(ISBN_PREFIX) ]

  def isbn? = same_book? && match_key.start_with?(ISBN_PREFIX)

  # Two live members; a title group also needs one member without ISBN (two different ISBNs are
  # two editions, not duplicates).
  def viable?
    members = books
    return false if members.limit(2).count < 2

    same_book? && !isbn? ? members.where(isbn: [ nil, "" ]).exists? : true
  end

  # Re-evaluates a group after its members changed: prunes it, or reopens a resolved group whose
  # kept book vanished or that gained a member after the decision.
  def refresh!
    return destroy unless viable?
    return if resolution_open?

    reopen! if (resolution_kept? && (kept_book.nil? || kept_book.removed_at)) || (resolved_at && books.where(created_at: resolved_at..).exists?)
  end

  def keep!(book, user)
    update!(resolution: :kept, kept_book: book, resolved_by: user, resolved_at: Time.current)
  end

  # Explicit, never automatic: keeps one book and moves the other members to the trash. Books of a
  # read-only library stay where they are. Returns the trashed and the skipped books.
  def keep_only!(book, user)
    others = books.where.not(id: book.id).includes(:library).to_a
    keep!(book, user)
    others.partition do |other|
      Trash.move!(other, by: user)
      true
    rescue Trash::Refused, FileBackups::Error, SystemCallError
      false
    end
  end

  def ignore!(user)
    update!(resolution: :ignored, kept_book: nil, resolved_by: user, resolved_at: Time.current)
  end

  def reopen!
    update!(resolution: :open, kept_book: nil, resolved_by: nil, resolved_at: nil)
  end
end
