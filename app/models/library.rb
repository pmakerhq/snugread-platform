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
  broadcasts_refreshes

  attr_readonly :slug, :kind, :path

  # The library the first-run wizard is still working on (its step is kept here so a sign-out resumes it).
  scope :in_setup, -> { where.not(setup_step: nil) }

  before_validation :set_slug, on: :create
  before_validation :set_managed_attributes, if: :managed?
  before_validation :resolve_external_path, if: -> { external? && new_record? }
  before_create :create_managed_directory, if: :managed?
  after_create_commit { LibraryScanJob.perform_later(self) }

  validates :name, presence: true, uniqueness: { case_sensitive: false }
  validates :slug, :path, presence: true, uniqueness: true
  validate :external_path_allowed, if: -> { external? && new_record? }
  validate :path_outside_protected_roots, :path_not_overlapping_libraries, on: :create
  validate :external_writable_possible, if: -> { external? && (new_record? || will_save_change_to_writable?) }

  class << self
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

  private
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
