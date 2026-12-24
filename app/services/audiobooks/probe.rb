module Audiobooks
  # Reads the length, names and chapters of audio files with ffprobe (argument array, no shell). Files are only read.
  module Probe
    # error_code: audiobooks.errors.*
    class Failed < StandardError
      attr_reader :code

      def initialize(code)
        @code = code
        super("audiobook: #{code}")
      end
    end

    MAX_CHAPTERS = 2000

    module_function

    # { title:, author:, duration:, tracks:, chapters: } for files in playing order.
    def call(paths, tracks:)
      probes = paths.map { file(_1) }
      starts = probes.each_with_object([ 0.0 ]) { |probe, all| all << (all.last + probe[:duration]) }
      { title: name(probes, paths), author: probes.first[:author], duration: starts.last,
        tracks: tracks.zip(probes).map { |track, probe| track.merge("duration" => probe[:duration]) },
        chapters: chapters(probes, starts, paths) }
    end

    def file(path)
      raise Failed, "missing" unless path

      out, err, status = Extractors::Pdf.run("ffprobe", "-v", "error", "-protocol_whitelist", "file", "-print_format", "json", "-show_format", "-show_chapters", path, timeout: 60)
      raise Failed, "no_tool" if status.nil? && err.to_s.include?("No such file")
      raise Failed, "unreadable" unless status&.success?

      data = JSON.parse(out.force_encoding("UTF-8").scrub)
      duration = data.dig("format", "duration").to_f
      raise Failed, "unreadable" unless duration.positive?

      tags = data.dig("format", "tags").to_h.transform_keys(&:downcase)
      { duration:, title: text(tags["title"]), album: text(tags["album"]), author: text(tags["album_artist"] || tags["artist"]),
        chapters: data["chapters"].to_a.first(MAX_CHAPTERS).map { { start: _1["start_time"].to_f, title: text(_1.dig("tags", "title")) } } }
    rescue JSON::ParserError
      raise Failed, "unreadable"
    end

    def text(value) = Extractors.clean(value)&.truncate(255)

    def name(probes, paths)
      first = probes.first
      File.extname(paths.first).casecmp?(".m4b") ? first[:title] || first[:album] : first[:album]
    end

    # The chapters written in the files; without any, one per file.
    def chapters(probes, starts, paths)
      probes.each_with_index.flat_map do |probe, index|
        inside = probe[:chapters].select { _1[:start] < probe[:duration] }
        inside = [ { start: 0.0, title: probe[:title] || File.basename(paths[index], ".*") } ] if inside.empty?
        inside.map { { "title" => _1[:title], "start" => (starts[index] + _1[:start]).round(3) } }
      end.first(MAX_CHAPTERS)
    end
  end
end
