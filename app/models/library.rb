require "fileutils"

# A named set of books bound to one folder. Managed libraries live under SNUGREAD_LIBRARY_ROOT
# and receive uploads; external libraries point at a folder mounted inside one of the
# SNUGREAD_EXTERNAL_ROOTS and are read-only unless the admin enables writing.
# == Schema Information
#
# Table name: libraries
#
#  id              :integer          not null, primary key
#  kind            :string           not null
#  last_scanned_at :datetime
#  name            :string           not null
#  path            :string           not null
#  setup_step      :string
#  slug            :string           not null
#  writable        :boolean          default(FALSE), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#
# Indexes
#
#  index_libraries_on_path  (path) UNIQUE
#  index_libraries_on_slug  (slug) UNIQUE
#
class Library < ApplicationRecord
  enum :kind, { managed: "managed", external: "external" }, validate: true

  has_many :books, dependent: :destroy
  has_many :audiobooks, dependent: :delete_all
  broadcasts_refreshes

  attr_readonly :slug, :kind, :path

  # The library the first-run wizard is still working on (its step is kept here so a sign-out resumes it).
  scope :in_setup, -> { where.not(setup_step: nil) }

  before_validation :set_slug, on: :create
  before_validation :set_managed_attributes, if: :managed?
  before_validation :resolve_external_path, if: -> { external? && new_record? }
  before_create :create_managed_directory, if: :managed?
  after_create_commit { LibraryScanJob.perform_later(self) }
  after_update_commit -> { LibraryFolderJob.perform_later(self) }, if: -> { managed? && saved_change_to_name? }

  validates :name, presence: true, uniqueness: { case_sensitive: false }
  validates :slug, :path, presence: true, uniqueness: true
  validate :external_path_allowed, if: -> { external? && new_record? }
  validate :path_outside_protected_roots, :path_not_overlapping_libraries, on: :create
  validate :external_writable_possible, if: -> { external? && (new_record? || will_save_change_to_writable?) }

  # What a library card shows (Sr::LibraryCardComponent). Counts follow the browse pages (Book.browsable);
  # busy matches the header activity (Books::LiveUpdates), to_review the "Needs review" filter.
  Stats = Data.define(:books, :series, :authors, :bytes, :last_added_at, :busy, :to_review, :problems) do
    def self.empty = new(books: 0, series: 0, authors: 0, bytes: 0, last_added_at: nil, busy: 0, to_review: 0, problems: 0)
  end
  SHELF_SIZE = 5

  class << self
    # Stats of every library in two grouped queries, whatever the number of libraries.
    # ponytail: scans the books table on each index view; cache it if huge libraries make the page slow.
    def stats
      browsable = "books.status IN ('pending', 'ready')"
      rows = Book.where(removed_at: nil).group(:library_id).pluck(:library_id, *[
        "SUM(#{browsable})", "COUNT(DISTINCT CASE WHEN #{browsable} THEN books.series_id END)",
        "COALESCE(SUM(CASE WHEN #{browsable} THEN books.file_size END), 0)", "MAX(CASE WHEN #{browsable} THEN books.created_at END)",
        "SUM(books.status = 'pending' OR (books.activity IS NOT NULL AND books.activity != 'enriching'))",
        "SUM(#{browsable} AND (#{Book::NEEDS_REVIEW_SQL}))", "SUM(books.status = 'failed')"
      ].map { |sql| Arel.sql(sql) })
      authors = Book.browsable.joins(:book_authors).group(:library_id).distinct.count(:author_id)
      rows.to_h do |id, books, series, bytes, last_added_at, busy, to_review, problems|
        [ id, Stats.new(books:, series:, authors: authors.fetch(id, 0), bytes:, busy:, to_review:, problems:,
                        last_added_at: last_added_at && Time.find_zone("UTC").parse(last_added_at)) ]
      end.tap { |stats| stats.default = Stats.empty }
    end

    # The covers on each card's shelf, in one query: books with a cover first, newest first.
    def shelves
      ranked = Book.browsable.select("books.*, ROW_NUMBER() OVER (PARTITION BY books.library_id ORDER BY NOT EXISTS (" \
        "SELECT 1 FROM active_storage_attachments WHERE record_type = 'Book' AND record_id = books.id AND name = 'cover'), " \
        "books.created_at DESC, books.id DESC) AS shelf_rank")
      Book.from(ranked, :books).where(shelf_rank: ..SHELF_SIZE).order(:library_id, :shelf_rank)
          .with_attached_cover.group_by(&:library_id).tap { |shelves| shelves.default = [] }
    end

    def managed_root
      resolve(ENV.fetch("SNUGREAD_LIBRARY_ROOT") { Rails.root.join("storage/library") })
    end

    # Existing folders only: an allowed root that is not mounted allows nothing.
    def external_roots
      ENV.fetch("SNUGREAD_EXTERNAL_ROOTS", "/books").split(":").compact_blank.map { |root| resolve(root) }.select(&:directory?)
    end

    # Disposable and backup areas: a library there could be purged or snapshotted by SnugRead itself.
    def protected_roots
      [ FileBackups.root,
        ENV.fetch("SNUGREAD_IMAGES_PATH") { Rails.root.join("storage/images") },
        Rails.root.join("storage/cache") ].map { |root| resolve(root) }
    end

    # Absolute path with symlinks resolved, even when the tail does not exist yet.
    def resolve(path)
      path = Pathname(path).expand_path
      return path.realpath if path.exist?

      path.root? ? path : resolve(path.dirname).join(path.basename)
    end

    def inside?(path, root)
      path == root || path.to_s.start_with?(File.join(root.to_s, ""))
    end

    def overlap?(a, b)
      inside?(a, b) || inside?(b, a)
    end
  end

  # The single question every file-changing feature asks.
  def writable?
    managed? || super
  end

  # Each book goes in its own short transaction, so the SQLite write lock is free in between. In a single long one,
  # clients syncing before the commit would store a server_time later than the changes they could not see yet, and
  # never receive them (see Syncable). Files stay on disk.
  def destroy
    books.find_each(&:destroy!)
    super
  end

  # Gives the folder of a managed library, and its address, the name of the library. The folder stays where it is on
  # disk, and never takes the place of another one: a taken name gets a "-2" suffix.
  def rename_folder!
    return unless managed? && (new_slug = slug_after_name) != slug

    old_path = path
    new_path = Pathname(old_path).dirname.join(new_slug).to_s
    transaction do
      # slug and path are read-only attributes: only this method changes them.
      self.class.where(id:).update_all(slug: new_slug, path: new_path, updated_at: Time.current)
      FileBackup.where("substr(original_path, 1, ?) = ?", old_path.length + 1, "#{old_path}/")
                .update_all([ "original_path = ? || substr(original_path, ?)", new_path, old_path.length + 1 ])
      File.rename(old_path, new_path)
    end
    reload.broadcast_refresh_later
  end

  # Whether the library is still in this folder: it may have been renamed since this record was loaded.
  def at?(folder) = self.class.exists?(id:, path: folder)

  # Removes a folder a file just left, and its parents, up to the library folder, as long as they are empty.
  def remove_empty_directories(dir)
    root = self.class.resolve(path)
    dir = self.class.resolve(dir)
    while self.class.inside?(dir, root) && dir != root && dir.directory? && dir.empty?
      dir.rmdir
      dir = dir.parent
    end
  rescue SystemCallError
    nil
  end

  private
    # The first free slug for the current name; its own when that one already fits.
    def slug_after_name
      base = name.to_s.parameterize.presence || "library"
      folder = Pathname(path).dirname
      (1..).each do |n|
        candidate = n == 1 ? base : "#{base}-#{n}"
        return candidate if candidate == slug
        return candidate unless self.class.exists?(slug: candidate) || folder.join(candidate).exist?
      end
    end

    def set_slug
      base = name.to_s.parameterize.presence || "library"
      self.slug = base
      suffix = 2
      while self.class.exists?(slug: slug)
        self.slug = "#{base}-#{suffix}"
        suffix += 1
      end
    end

    def set_managed_attributes
      self.writable = true
      self.path = self.class.managed_root.join(slug).to_s if new_record? && slug.present?
    end

    def resolve_external_path
      return if path.blank? || !Pathname(path).absolute?

      self.path = self.class.resolve(path).to_s
    end

    def external_path_allowed
      return errors.add(:path, :blank) if path.blank?
      return errors.add(:path, :not_absolute) unless Pathname(path).absolute?
      # Containment first: never touch a user-provided path outside the allowed roots.
      return errors.add(:path, :outside_roots) unless self.class.external_roots.any? { |root| self.class.inside?(Pathname(path), root) }
      return errors.add(:path, :not_found) unless File.exist?(path)
      return errors.add(:path, :not_directory) unless File.directory?(path)

      errors.add(:path, :not_readable) unless File.readable?(path) && File.executable?(path)
    end

    def path_outside_protected_roots
      return if path.blank? || !Pathname(path).absolute?

      errors.add(:path, :protected) if self.class.protected_roots.any? { |root| self.class.overlap?(Pathname(path), root) }
    end

    def path_not_overlapping_libraries
      return if path.blank? || !Pathname(path).absolute?

      errors.add(:path, :overlaps) if self.class.where.not(id: id).pluck(:path).any? { |other| self.class.overlap?(Pathname(path), Pathname(other)) }
    end

    def external_writable_possible
      errors.add(:writable, :not_writable) if writable && path.present? && !File.writable?(path)
    end

    def create_managed_directory
      FileUtils.mkdir_p(path)
    rescue SystemCallError
      errors.add(:path, :not_creatable)
      throw :abort
    end
end
