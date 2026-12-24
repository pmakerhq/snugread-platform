module Audiobooks
  # A few minutes of one audio file, copied without decoding into a temporary file for the transcription server.
  class Piece
    class Unreadable < StandardError; end

    # The piece that starts at a time of the audiobook, inside one file; nil at the end.
    def self.at(audiobook, time, length)
      index = audiobook.track_starts.rindex { _1 <= time + 0.05 }
      start = audiobook.track_starts[index]
      finish = start + audiobook.tracks[index]["duration"]
      return if audiobook.duration - time < 1
      return at(audiobook, finish, length) if finish - time < 1

      new(path: audiobook.track_path(index), start:, from: [ time - start, 0 ].max, length: [ length, finish - time ].min)
    end

    def initialize(path:, start:, from:, length:)
      @path = path
      @start = start
      @from = from
      @length = length
    end

    # Where it ends in the audiobook.
    def finish = @start + @from + @length

    def cut
      raise Unreadable, "missing file" unless @path

      Dir.mktmpdir("snugread-audio") do |dir|
        m4b = File.extname(@path).casecmp?(".m4b")
        output = File.join(dir, m4b ? "piece.m4a" : "piece.mp3")
        _out, err, status = Extractors::Pdf.run("ffmpeg", "-nostdin", "-v", "error", "-protocol_whitelist", "file", "-ss", @from.to_s, "-t", @length.to_s, "-i", @path,
                                                "-map", "0:a:0", "-c", "copy", "-map_chapters", "-1", "-map_metadata", "-1", "-f", m4b ? "ipod" : "mp3", output, timeout: 120)
        raise Unreadable, err.to_s.truncate(200) unless status&.success? && File.size?(output)

        yield output
      end
    end

    # Times of the piece as times of the audiobook.
    def shift(segments)
      segments.map { _1.merge("start" => _1["start"].to_f + @start + @from, "end" => _1["end"].to_f + @start + @from) }
    end
  end
end
