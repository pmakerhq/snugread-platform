require "zip"

# Breaks a generated EPUB on purpose (nothing broken is committed): the rezip goes through Epub::Package.
module EpubDefects
  CAFE = "Caf\u00E9 d\u00E9j\u00E0 vu".freeze

  # Yields the Epub::Package, then replaces the file with the modified archive.
  def rewrite_epub(path)
    temp = "#{path}.rewrite"
    Epub::Package.open(path) do |package|
      yield package
      package.write(temp)
    end
    File.rename(temp, path)
    path
  end

  def entry_text(path, name) = Zip::File.open(path.to_s) { |zip| zip.read(name) }.force_encoding("UTF-8")

  # chapter3 saved as ISO-8859-1 with no XML declaration.
  def break_encoding(path)
    rewrite_epub(path) do |package|
      text = package.read("OEBPS/chapter3.xhtml").force_encoding("UTF-8").sub(/\A<\?xml[^>]*\?>\s*/, "")
      package.replace("OEBPS/chapter3.xhtml", text.encode("ISO-8859-1"))
    end
  end

  # Links spelled "Chapter1.xhtml" for the NCX and the nav, plus a dead anchor and a dead file in the NCX.
  def break_toc(path)
    rewrite_epub(path) do |package|
      ncx = package.read("OEBPS/toc.ncx").force_encoding("UTF-8")
        .sub('src="chapter1.xhtml"', 'src="Chapter1.xhtml"')
        .sub('src="chapter2.xhtml"', 'src="chapter2.xhtml#nowhere"')
        .sub("</navMap>", '<navPoint id="n9" playOrder="9"><navLabel><text>Ghost</text></navLabel><content src="ghost.xhtml"/></navPoint></navMap>')
      nav = package.read("OEBPS/nav.xhtml").force_encoding("UTF-8").sub('href="chapter1.xhtml"', 'href="Chapter1.xhtml"')
      package.replace("OEBPS/toc.ncx", ncx)
      package.replace("OEBPS/nav.xhtml", nav)
    end
  end

  def remove_language(path)
    rewrite_epub(path) { |package| package.replace("OEBPS/content.opf", package.read("OEBPS/content.opf").force_encoding("UTF-8").sub(%r{<dc:language>.*?</dc:language>}, "")) }
  end
end

RSpec.configure { |config| config.include EpubDefects }
