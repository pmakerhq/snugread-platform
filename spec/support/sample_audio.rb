# Audio files for specs: silence with the tags and chapters asked for, made on the fly with ffmpeg.
module SampleAudio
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

  # An EPUB that reads itself aloud (Media Overlays): one audio file per chapter, one piece of it per paragraph.
  # chapters: { title => paragraphs }. Silent, `seconds` for each paragraph.
  def narrated_epub(path, chapters, title: "Narrated", seconds: 2)
    entries = {}
    chapters.each_with_index do |(name, paragraphs), i|
      Dir.mktmpdir { |dir| entries["OEBPS/c#{i}.mp3"] = mp3(File.join(dir, "a.mp3"), seconds: (paragraphs.size + 1) * seconds).binread }
      texts = [ "<h2 id='p0'>#{name}</h2>", *paragraphs.each_with_index.map { |text, j| "<p id='p#{j + 1}'>#{ERB::Util.html_escape(text)}</p>" } ]
      entries["OEBPS/c#{i}.xhtml"] = %(<html xmlns="http://www.w3.org/1999/xhtml"><head><title>T</title></head><body>#{texts.join}</body></html>)
      pars = texts.each_index.map { |j| %(<par><text src="c#{i}.xhtml#p#{j}"/><audio src="c#{i}.mp3" clipBegin="#{j * seconds}s" clipEnd="0:00:#{format("%02d", (j + 1) * seconds)}.000"/></par>) }
      entries["OEBPS/c#{i}.smil"] = %(<smil xmlns="http://www.w3.org/ns/SMIL" version="3.0"><body>#{pars.join}</body></smil>)
    end
    links = chapters.keys.each_with_index.map { |name, i| %(<li><a href="c#{i}.xhtml">#{name}</a></li>) }.join
    entries["OEBPS/nav.xhtml"] = %(<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><body><nav epub:type="toc"><ol>#{links}</ol></nav></body></html>)
    items = chapters.size.times.map do |i|
      %(<item id="c#{i}" href="c#{i}.xhtml" media-type="application/xhtml+xml" media-overlay="s#{i}"/><item id="s#{i}" href="c#{i}.smil" media-type="application/smil+xml"/><item id="a#{i}" href="c#{i}.mp3" media-type="audio/mpeg"/>)
    end.join
    build_epub(path, metadata: %(<dc:title>#{title}</dc:title><dc:language>en</dc:language><meta property="media:active-class">reading</meta>), entries:,
                     manifest: %(#{items}<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/></manifest><spine>#{chapters.size.times.map { %(<itemref idref="c#{_1}"/>) }.join}</spine><manifest>))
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
