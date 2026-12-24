module Audiobooks
  # Keeps the audiobooks of one library aligned with its folder, from the audio files LibraryScanJob met. An M4B file is
  # an audiobook; so is a folder with MP3 files, those of its "CD 1", "CD 2" folders included. MP3 files at the root
  # of the library belong to nothing. A moved or renamed audiobook keeps its row, and so its book.
  class Scan
    EXTENSIONS = Audiobook::CONTENT_TYPES.keys.freeze
    DISC = /\A(?:cd|dis[ck]|disque|part|partie|teil)[ _.-]*\d+\z/i

    def self.audio?(path) = EXTENSIONS.include?(File.extname(path).downcase)

    # files: [ path in the library, stat ]. mounted: false when the folder looks empty, as an unmounted disk does.
    def initialize(library, files, mounted: true)
      @library = library
      @files = files
      @mounted = mounted
    end

    def call
      rows = @library.audiobooks.index_by(&:relative_path)
      found = groups
      gone = rows.except(*found.keys).values
      found.each do |path, files|
        tracks = files.map { |file, stat| { "path" => file, "size" => stat.size } }
        fingerprint = Digest::SHA256.hexdigest(files.map { |_, stat| [ stat.size, stat.mtime.to_i ] }.to_json)
        row = rows[path] || moved(gone, fingerprint) || @library.audiobooks.new
        gone.delete(row)
        update(row, path, tracks, fingerprint)
      end
      gone.reject(&:missing?).each { _1.update!(status: :missing) } if @mounted
    end

    private

    def groups
      @files.group_by { |path, _| key(path) }.except(nil).transform_values { |files| files.sort_by { |path, _| natural(path) } }
    end

    def key(path)
      return path if File.extname(path).casecmp?(".m4b")

      folder = File.dirname(path)
      folder = File.dirname(folder) if File.basename(folder).match?(DISC)
      folder unless folder == "."
    end

    def natural(path) = path.downcase.split(/(\d+)/).map { _1.match?(/\A\d/) ? [ 0, _1.to_i, "" ] : [ 1, 0, _1 ] }

    # Same sizes and dates in the same order, at a path that was not there.
    def moved(gone, fingerprint)
      gone.find { _1.fingerprint == fingerprint } ||
        Audiobook.missing.where(fingerprint:).where.not(library: @library).first
    end

    def update(row, path, tracks, fingerprint)
      if row.fingerprint == fingerprint
        tracks.each_with_index { |track, index| track["duration"] = row.tracks[index]["duration"] }
        row.assign_attributes(library: @library, relative_path: path, tracks:)
        row.status = row.duration ? :ready : :pending if row.missing?
      else
        # Other files at the same place: their chapters and times are other ones.
        row.alignment&.destroy!
        row.assign_attributes(relative_path: path, tracks:, fingerprint:, status: :pending, error_code: nil, chapters: [], places: [], duration: nil)
      end
      row.save! if row.changed?
      AudiobookAnalysisJob.perform_later(row) if row.saved_changes? || row.failed? || (row.pending? && row.updated_at < 1.hour.ago)
    end
  end
end
