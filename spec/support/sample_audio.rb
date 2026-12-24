# Audio files for specs: silence with the tags and chapters asked for, made on the fly with ffmpeg.
module SampleAudio
  module_function

  # chapters: { title => seconds }
  def m4b(path, title: "Emma", author: "Jane Austen", chapters: { "Chapter 1" => 20, "Chapter 2" => 30, "Chapter 3" => 10 })
    at = 0
    marks = chapters.map do |name, seconds|
      from = at
      "[CHAPTER]\nTIMEBASE=1/1\nSTART=#{from}\nEND=#{at += seconds}\ntitle=#{name}\n"
    end
    Tempfile.create([ "chapters", ".txt" ]) do |file|
      file.write(";FFMETADATA1\ntitle=#{title}\nartist=#{author}\n#{marks.join}")
      file.close
      write(path, at, "-f", "ffmetadata", "-i", file.path, "-map_metadata", "1", "-map", "0:a", "-c:a", "aac", "-f", "ipod")
    end
  end

  def mp3(path, seconds: 10, title: nil, album: nil, author: nil)
    tags = { title:, album:, artist: author }.compact.flat_map { |key, value| [ "-metadata", "#{key}=#{value}" ] }
    write(path, seconds, *tags, "-c:a", "libmp3lame")
  end

  def write(path, seconds, *options)
    FileUtils.mkdir_p(File.dirname(path))
    done = system("ffmpeg", "-nostdin", "-v", "error", "-y", "-f", "lavfi", "-t", seconds.to_s, "-i", "anullsrc=r=16000:cl=mono", *options, "-b:a", "16k", path.to_s)
    raise "ffmpeg is needed for this spec" unless done

    time = 1.hour.ago.to_time
    File.utime(time, time, path)
    Pathname(path)
  end
end
RSpec.configure { |config| config.include SampleAudio }
