require "zip"
require "zlib"
require "vips"
require "digest"
require "fileutils"
require "securerandom"

module Snugread
  # Builds small, valid, deterministic book files on the fly (EPUB, PDF, CBZ, CBR, MOBI/AZW3) for specs and the dev library. Nothing here is committed or downloaded.
  module SampleBooks
    module_function

    # name => [ author, series (or nil) ]
    CATALOG = [
      [ "Ada Marlowe", "The Lantern Cycle", [ "A Light in the Fog", "The Harbour Road", "Salt and Iron", "The Last Lantern" ] ],
      [ "Ada Marlowe", nil, [ "Quiet Rooms", "The Clockmaker's Daughter" ] ],
      [ "Bastien Roy", "Chronicles of Vale", [ "The Gate of Vale", "Ash over Vale", "A Crown of Moss" ] ],
      [ "Bastien Roy", nil, [ "Ten Thousand Steps" ] ],
      [ "Chiara Bellini", "Station Eleven Days", [ "Departures", "Delays", "Arrivals" ] ],
      [ "Chiara Bellini", nil, [ "The Olive Grove", "Letters from Trieste", "A Small Hotel" ] ],
      [ "Dmitri Volkov", "Orbit Files", [ "Perihelion", "Aphelion", "Apogee", "Perigee", "Syzygy" ] ],
      [ "Dmitri Volkov", nil, [ "The Long Silence", "Cold Equations of Love" ] ],
      [ "Elsie Thornton", nil, [ "Garden Notes", "A Year of Bread", "The Beekeeper's Almanac", "Winter Birds" ] ],
      [ "Farid Haddad", nil, [ "Maps of Salt", "The Ninth Courtyard", "Sparrows of Aleppo", "The Salt Merchant", "Rooftops of Fez" ] ]
    ].freeze

    COVERLESS = [ "Quiet Rooms", "Winter Birds", "A Small Hotel" ].freeze

    # Fills dir (created if needed) with 40 books; returns the created paths.
    def populate(dir)
      dir = Pathname(dir)
      paths = []
      CATALOG.each do |author, series, titles|
        titles.each_with_index do |title, index|
          position = index + 1
          folder = dir.join(*[ author, series ].compact)
          name = series ? format("%<series>s %<n>02d - %<title>s", series:, n: position, title:) : title
          paths << epub(folder.join("#{name}.epub"), title:, author:, series:, position: series && position,
                                                      cover: !COVERLESS.include?(title))
        end
      end
      paths << pdf(dir.join("Ada Marlowe", "Field Guide to Lighthouses.pdf"), title: "Field Guide to Lighthouses", author: "Ada Marlowe")
      paths << pdf(dir.join("Elsie Thornton", "Preserving Fruit.pdf"), title: "Preserving Fruit", author: "Elsie Thornton", pages: 5)
      paths << pdf(dir.join("Dmitri Volkov", "Orbital Mechanics Primer.pdf"), title: "Orbital Mechanics Primer", author: "Dmitri Volkov")
      paths << cbz(dir.join("Comics", "Tiny Heroes 01.cbz"), title: "Tiny Heroes", number: 1)
      paths << cbz(dir.join("Comics", "Tiny Heroes 02.cbz"), title: "Tiny Heroes", number: 2)
      paths << cbr(dir.join("Comics", "Moonbase Zero 01.cbr"))
      paths << mobi(dir.join("Farid Haddad", "Dust and Lanterns.mobi"), title: "Dust and Lanterns", authors: [ "Farid Haddad" ], chapters: 3)
      paths << corrupt(dir.join("Broken", "Corrupt Book.epub"))
      # Old enough for the scanner not to treat them as files still being copied.
      paths.each { |path| File.utime(Time.now - 3600, Time.now - 3600, path) }
      paths
    end

    def epub(path, title:, author:, series: nil, position: nil, language: "en", cover: true, chapters: 3, text: nil, extra_body: "", **)
      path = prepare(path)
      uid = "urn:uuid:#{Digest::SHA1.hexdigest("#{author}/#{title}").unpack("a8a4a4a4a12").join("-")}"
      chapter_files = (1..chapters).map { |i| [ "chapter#{i}.xhtml", "Chapter #{i}", chapter_body(title, i, i == chapters ? text : nil) + (i == 1 ? extra_body : "") ] }
      Zip::OutputStream.open(path.to_s, suppress_extra_fields: :zip64) do |zip|
        zip.put_next_entry(entry("mimetype", Zip::Entry::STORED))
        zip.write "application/epub+zip"
        put(zip, "META-INF/container.xml", <<~XML)
          <?xml version="1.0"?>
          <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
            <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
          </container>
        XML
        put(zip, "OEBPS/content.opf", opf(uid:, title:, author:, series:, position:, language:, cover:, chapter_files:))
        put(zip, "OEBPS/nav.xhtml", nav(title, chapter_files))
        put(zip, "OEBPS/toc.ncx", ncx(uid, title, chapter_files))
        chapter_files.each { |file, heading, body| put(zip, "OEBPS/#{file}", xhtml(heading, body)) }
        if cover
          zip.put_next_entry(entry("OEBPS/cover.jpg"))
          zip.write cover_image(title, author, format: ".jpg")
        end
      end
      path
    end

    # Minimal one-font PDF with Title/Author metadata and one text line per page. `info` replaces the
    # info dictionary body with raw PDF syntax ("" = empty dictionary); `encrypted` adds a standard
    # security handler whose user password is unknown, so readers cannot open it.
    # `outline` is a list of [title, page] bookmarks.
    # text: false leaves the pages without a text layer, like a scanned comic.
    # broken_xref: startxref points past the real table, as in files rewritten by some tools. pdf-reader
    # rejects it (MalformedPDFError); Poppler and qpdf rebuild the table.
    def pdf(path, title:, author: "Unknown", pages: 3, info: nil, encrypted: false, outline: [], text: true, broken_xref: false)
      path = prepare(path)
      outlines_id = 4 + (pages * 2)
      objects = [ "<< /Type /Catalog /Pages 2 0 R#{" /Outlines #{outlines_id} 0 R" if outline.any?} >>",
                  "<< /Type /Pages /Kids [#{(0...pages).map { |i| "#{4 + (i * 2)} 0 R" }.join(' ')}] /Count #{pages} >>",
                  "<< #{info || "/Title (#{pdf_escape(title)}) /Author (#{pdf_escape(author)})"} >>" ]
      pages.times do |i|
        stream = text ? "BT /F1 24 Tf 72 700 Td (#{pdf_escape(title)} - page #{i + 1}) Tj ET" : "0 0 1 rg 72 72 468 648 re f"
        objects << "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents #{5 + (i * 2)} 0 R " \
                   "/Resources << /Font << /F1 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> >> >> >>"
        objects << "<< /Length #{stream.bytesize} >>\nstream\n#{stream}\nendstream"
      end
      if outline.any?
        first_item = outlines_id + 1
        last_item = outlines_id + outline.size
        objects << "<< /Type /Outlines /First #{first_item} 0 R /Last #{last_item} 0 R /Count #{outline.size} >>"
        outline.each_with_index do |(text, page), i|
          id = first_item + i
          links = [ ("/Prev #{id - 1} 0 R" if i.positive?), ("/Next #{id + 1} 0 R" if id < last_item) ].compact.join(" ")
          objects << "<< /Title (#{pdf_escape(text)}) /Parent #{outlines_id} 0 R #{links} /Dest [#{4 + ((page - 1) * 2)} 0 R /Fit] >>"
        end
      end
      objects << "<< /Filter /Standard /V 1 /R 2 /P -4 /O <#{'11' * 32}> /U <#{'22' * 32}> >>" if encrypted
      out = +"%PDF-1.4\n"
      offsets = objects.each_with_index.map do |object, i|
        offset = out.bytesize
        out << "#{i + 1} 0 obj\n#{object}\nendobj\n"
        offset
      end
      xref = out.bytesize
      out << "xref\n0 #{objects.size + 1}\n0000000000 65535 f \n"
      offsets.each { |o| out << format("%010d 00000 n \n", o) }
      out << "trailer\n<< /Size #{objects.size + 1} /Root 1 0 R /Info 3 0 R#{encrypted ? " /Encrypt #{objects.size} 0 R /ID [<00> <00>]" : ""} >>\nstartxref\n#{broken_xref ? out.bytesize + 4096 : xref}\n%%EOF\n"
      path.binwrite(out)
      path
    end

    # comic_info: false writes pages only, like most scanned comics.
    def cbz(path, title: "Sample Comic", number: 1, pages: 3, comic_info: true, **)
      path = prepare(path)
      Zip::OutputStream.open(path.to_s) do |zip|
        comic_entries(title, number, pages).drop(comic_info ? 0 : 1).each do |name, bytes|
          zip.put_next_entry(entry(name, Zip::Entry::STORED))
          zip.write bytes
        end
      end
      path
    end

    # RAR4 with stored (uncompressed) entries: there is no RAR writer, but the format is simple.
    # entries: [[name, bytes]]; encrypted only sets the flag (the data stays readable bytes).
    def rar(path, entries, encrypted: false, volume: false)
      path = prepare(path)
      out = "Rar!\x1A\x07\x00".b + rar_block([ 0x73, volume ? 1 : 0, 13, 0, 0 ].pack("CvvvV"))
      entries.each do |name, bytes|
        name = name.b
        flags = 0x8000 | (encrypted ? 0x404 : 0)
        salt = encrypted ? "\0".b * 8 : "".b
        head = [ 0x74, flags, 32 + name.bytesize + salt.bytesize, bytes.bytesize, bytes.bytesize, 3, Zlib.crc32(bytes), 0, 20, 0x30, name.bytesize, 0x20 ].pack("CvvVVCVVCCvV")
        out << rar_block(head + name + salt) << bytes.b
      end
      path.binwrite(out << "\xC4\x3D\x7B\x00\x40\x07\x00".b)
      path
    end

    # Real, readable MOBI (also used for AZW3, the extension decides): PalmDB header, record 0 with
    # the MOBI header and EXTH block, one text record and a cover image record. `exth:` adds raw
    # [type, value] records; `cover_offset: nil` omits EXTH 201; `encryption: 2` sets the DRM flag.
    # `chapters: n` writes a readable book: a contents page (guide + filepos links) and n chapters, one section each.
    # `compression: 2` PalmDOC-compresses the text records (17480 only sets the HUFF/CDIC flag); `trailing: true` appends a trailing entry to each record.
    def mobi(path, title: "Sample Mobi", authors: [ "Ada Marlowe" ], publisher: "Snug Press", language: "en", isbn: nil,
             description: nil, subjects: [], published: nil, cover: true, cover_offset: 0, encryption: 0, encoding: 65001,
             with_exth: true, exth: [], chapters: 0, compression: 1, trailing: false, **)
      path = prepare(path)
      enc = encoding == 1252 ? Encoding::Windows_1252 : Encoding::UTF_8
      text = ->(value) { value.to_s.encode(enc, invalid: :replace, undef: :replace).b }
      records = [ [ 100, authors ], [ 101, publisher ], [ 103, description ], [ 104, isbn ], [ 105, subjects ],
                  [ 106, published ], [ 524, language ], [ 503, title ] ]
                .flat_map { |type, values| Array(values).map { |value| [ type, text.call(value) ] } }
      records << [ 201, [ cover_offset ].pack("N") ] if cover && cover_offset
      records.concat(exth)
      exth_block = ""
      if with_exth
        body = records.map { |type, value| [ type, value.bytesize + 8 ].pack("NN") + value.b }.join
        exth_block = "EXTH" + [ body.bytesize + 12, records.size ].pack("NN") + body
        exth_block += "\0" * ((4 - (exth_block.bytesize % 4)) % 4)
      end
      body_text = chapters.positive? ? mobi_text(title, chapters).b : "A short text record.".b
      text_records = body_text.scan(/.{1,4096}/mn)
      text_records = text_records.map { palmdoc(_1) } if compression == 2
      text_records = text_records.map { _1 + "\x01\x02\x03\x84".b } if trailing
      name = text.call(title)
      header_length = 232
      name_offset = 16 + header_length + exth_block.bytesize
      mobi_header = [ "MOBI", header_length, 2, encoding, 0, 6 ].pack("a4NNNNN").b
      mobi_header = mobi_header.ljust(header_length, "\0".b)
      # Offsets from the start of record 0, whose first 16 bytes are the PalmDOC header.
      mobi_header[0x54 - 16, 8] = [ name_offset, name.bytesize ].pack("NN")
      mobi_header[0x5C - 16, 4] = [ 9 ].pack("N")
      mobi_header[0x6C - 16, 4] = [ text_records.size + 1 ].pack("N")
      mobi_header[0x80 - 16, 4] = [ with_exth ? 0x40 : 0 ].pack("N")
      mobi_header[0xF2 - 16, 2] = [ 2 ].pack("n") if trailing
      record0 = [ compression, 0, body_text.bytesize, text_records.size, 4096, encryption, 0 ].pack("nnNnnnn") + mobi_header + exth_block + name + "\0\0".b
      images = cover ? [ cover_image(title, authors.first.to_s, format: ".jpg", width: 300, height: 450) ] : []
      bodies = [ record0, *text_records, *images ]
      offset = 78 + (8 * bodies.size) + 2
      table = bodies.each_with_index.map do |body, i|
        [ offset, 2 * i ].pack("NN").tap { offset += body.bytesize }
      end
      head = [ title.to_s.tr(" ", "_") ].pack("a32") + ("\0" * 28) + "BOOKMOBI" + ("\0" * 4) + [ 0, bodies.size ].pack("Nn")
      path.binwrite(head.b + table.join + "\0\0" + bodies.join)
      path
    end

    # PalmDOC LZ77: literals, plus back references of 3..10 bytes within 2047 bytes (naive search, sample text only).
    def palmdoc(data)
      out = "".b
      i = 0
      while i < data.bytesize
        best = (1..[ i, 2047 ].min).each_with_object([ 0, 0 ]) do |distance, found|
          length = 0
          length += 1 while length < 10 && i + length < data.bytesize && data.getbyte(i + length) == data.getbyte(i - distance + length)
          found.replace([ length, distance ]) if length > found[0]
        end
        if best[0] >= 3
          out << [ 0x8000 | (best[1] << 3) | (best[0] - 3) ].pack("n")
          i += best[0]
        else
          byte = data.getbyte(i)
          out << (byte == 0 || byte.between?(9, 0x7F) ? byte.chr : [ 1, byte ].pack("CC"))
          i += 1
        end
      end
      out
    end

    def cbr(path, title: "Moonbase Zero", number: 1, pages: 3, **)
      rar(path, comic_entries(title, number, pages))
    end

    def comic_entries(title, number, pages)
      info = <<~XML
        <?xml version="1.0"?>
        <ComicInfo><Title>#{h(title)} ##{number}</Title><Series>#{h(title)}</Series><Number>#{number}</Number><PageCount>#{pages}</PageCount></ComicInfo>
      XML
      [ [ "ComicInfo.xml", info ] ] +
        Array.new(pages) { |i| [ format("page-%03d.png", i + 1), cover_image("#{title} ##{number}", "page #{i + 1}", format: ".png", width: 400, height: 600) ] }
    end

    def rar_block(body) = [ Zlib.crc32(body) & 0xFFFF ].pack("v") + body

    # MOBI 6 text: sections split at <mbp:pagebreak/>, a guide pointing at the contents page, and
    # `filepos` links (10-digit byte offsets, so the text keeps its length between the two passes).
    def mobi_text(title, chapters)
      pagebreak = "<mbp:pagebreak/>"
      pos = ->(offset) { format("%010d", offset) }
      render = lambda do |toc_at, chapter_at|
        guide = %(<guide><reference type="toc" title="Contents" filepos=#{pos.(toc_at)} /></guide>)
        links = chapter_at.each_with_index.map { |at, i| %(<p><a filepos=#{pos.(at)}>Chapter #{i + 1}</a></p>) }.join
        sections = [ "<html><head>#{guide}</head><body><h1>#{h(title)}</h1>", "<h2>Contents</h2>#{links}" ] +
                   (1..chapters).map { |i| "<h2>Chapter #{i}</h2>#{chapter_body(title, i)}" }
        sections.each_with_index.map { |section, i| i.zero? ? section : pagebreak + section }.join + "</body></html>"
      end
      draft = render.(0, Array.new(chapters, 0))
      starts = draft.b.enum_for(:scan, /<mbp:pagebreak\/>/).map { Regexp.last_match.end(0) }
      render.(starts.first, starts.drop(1))
    end

    def corrupt(path)
      prepare(path).tap { |p| p.binwrite(Random.new(42).bytes(256)) }
    end

    # Cover drawn with ruby-vips: background color derived from the title, then title and author.
    def cover_image(title, author, format: ".jpg", width: 600, height: 900)
      hue = Digest::MD5.hexdigest(title).to_i(16)
      rgb = [ 40 + (hue % 120), 40 + ((hue >> 8) % 120), 40 + ((hue >> 16) % 120) ]
      image = Vips::Image.black(width, height).new_from_image(rgb).copy(interpretation: :srgb)
      image = overlay_text(image, title, 0.12, 420)
      image = overlay_text(image, author, 0.80, 240)
      image.write_to_buffer(format)
    end

    def overlay_text(image, text, y_ratio, dpi)
      mask = Vips::Image.text(text, width: image.width - 80, dpi:, align: :centre, wrap: :word)
      white = mask.new_from_image([ 255, 255, 255 ]).copy(interpretation: :srgb).bandjoin(mask)
      image.bandjoin(255).composite2(white, :over, x: (image.width - mask.width) / 2, y: (image.height * y_ratio).to_i).extract_band(0, n: 3)
    rescue Vips::Error
      image # no text support in this libvips build: plain colored cover
    end

    def prepare(path)
      Pathname(path).tap { |p| p.dirname.mkpath }
    end

    # Fixed timestamp: zip entries otherwise embed the current time (2s resolution), so the same book
    # generated twice may differ byte for byte and break checksum-based duplicate detection.
    def entry(name, method = Zip::Entry::DEFLATED)
      Zip::Entry.new("", name, compression_method: method, time: Zip::DOSTime.new(2020, 1, 1))
    end

    def put(zip, name, content)
      zip.put_next_entry(entry(name))
      zip.write content
    end

    def h(text) = text.to_s.encode(xml: :text)

    def pdf_escape(text) = text.to_s.gsub(/[\\()]/) { |c| "\\#{c}" }

    # text: extra paragraph, used to give a generated book a findable passage.
    def chapter_body(title, index, text = nil)
      paragraphs = Array.new(4) { |n| "<p>#{h(title)}, chapter #{index}, paragraph #{n + 1}. " + ("The quick brown fox jumps over the lazy dog. " * 6) + "</p>" }
      paragraphs << "<p>#{h(text)}</p>" if text
      paragraphs.join("\n")
    end

    def xhtml(heading, body)
      <<~XML
        <?xml version="1.0" encoding="utf-8"?>
        <!DOCTYPE html>
        <html xmlns="http://www.w3.org/1999/xhtml"><head><title>#{h(heading)}</title></head><body><h1>#{h(heading)}</h1>
        #{body}
        </body></html>
      XML
    end

    def opf(uid:, title:, author:, series:, position:, language:, cover:, chapter_files:)
      collection = series ? <<~XML : ""
        <meta property="belongs-to-collection" id="series">#{h(series)}</meta>
        <meta refines="#series" property="collection-type">series</meta>
        <meta refines="#series" property="group-position">#{position}</meta>
        <meta name="calibre:series" content="#{h(series)}"/>
        <meta name="calibre:series_index" content="#{position}"/>
      XML
      <<~XML
        <?xml version="1.0" encoding="utf-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:identifier id="uid">#{uid}</dc:identifier>
            <dc:title>#{h(title)}</dc:title>
            <dc:creator>#{h(author)}</dc:creator>
            <dc:language>#{language}</dc:language>
            <dc:publisher>Snugread Sample Press</dc:publisher>
            <meta property="dcterms:modified">2020-01-01T00:00:00Z</meta>
            #{collection}#{'<meta name="cover" content="cover"/>' if cover}
          </metadata>
          <manifest>
            <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
            <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
            #{'<item id="cover" href="cover.jpg" media-type="image/jpeg" properties="cover-image"/>' if cover}
            #{chapter_files.each_with_index.map { |(file, _), i| %(<item id="c#{i + 1}" href="#{file}" media-type="application/xhtml+xml"/>) }.join("\n    ")}
          </manifest>
          <spine toc="ncx">
            #{chapter_files.each_index.map { |i| %(<itemref idref="c#{i + 1}"/>) }.join("\n    ")}
          </spine>
        </package>
      XML
    end

    def nav(title, chapter_files)
      items = chapter_files.map { |file, heading, _| %(<li><a href="#{file}">#{h(heading)}</a></li>) }.join
      <<~XML
        <?xml version="1.0" encoding="utf-8"?>
        <!DOCTYPE html>
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>#{h(title)}</title></head>
        <body><nav epub:type="toc"><ol>#{items}</ol></nav></body></html>
      XML
    end

    def ncx(uid, title, chapter_files)
      points = chapter_files.each_with_index.map do |(file, heading, _), i|
        %(<navPoint id="n#{i + 1}" playOrder="#{i + 1}"><navLabel><text>#{h(heading)}</text></navLabel><content src="#{file}"/></navPoint>)
      end.join
      <<~XML
        <?xml version="1.0" encoding="utf-8"?>
        <ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
          <head><meta name="dtb:uid" content="#{uid}"/></head>
          <docTitle><text>#{h(title)}</text></docTitle>
          <navMap>#{points}</navMap>
        </ncx>
      XML
    end
  end
end
