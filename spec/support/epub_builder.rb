require "zip"

# Builds small EPUBs from a metadata snippet: generated on the fly, nothing committed.
module EpubBuilder
  PNG = Snugread::SampleBooks.cover_image("Cover", "Test", format: ".png", width: 200, height: 300)

  CONTAINER = <<~XML.freeze
    <?xml version="1.0"?>
    <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
      <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
    </container>
  XML

  # metadata: inner XML of <metadata>; manifest/guide: inner XML; entries: extra "path" => bytes.
  # container: false drops container.xml; opf_path: where the package lives (must match CONTAINER unless given).
  def build_epub(path, metadata:, manifest: "", guide: "", entries: {}, version: "3.0", container: CONTAINER, opf_path: "OEBPS/content.opf")
    opf = <<~XML
      <?xml version="1.0" encoding="utf-8"?>
      <package xmlns="http://www.idpf.org/2007/opf" version="#{version}" unique-identifier="uid">
        <metadata xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:opf="http://www.idpf.org/2007/opf">
          #{metadata}
        </metadata>
        <manifest>#{manifest}</manifest>
        <guide>#{guide}</guide>
      </package>
    XML
    FileUtils.mkdir_p(File.dirname(path))
    Zip::OutputStream.open(path.to_s) do |zip|
      zip.put_next_entry("mimetype", nil, nil, Zip::Entry::STORED)
      zip.write "application/epub+zip"
      if container
        zip.put_next_entry("META-INF/container.xml")
        zip.write container
      end
      zip.put_next_entry(opf_path)
      zip.write opf
      entries.each do |name, content|
        zip.put_next_entry(name)
        zip.write content
      end
    end
    path.to_s
  end
end

RSpec.configure { |config| config.include EpubBuilder }
