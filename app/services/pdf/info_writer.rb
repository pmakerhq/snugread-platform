require "tmpdir"

module Pdf
  # Writes title, authors, description and tags into the document information dictionary of a PDF
  # with qpdf's JSON update (qpdf 11+, Apache-2.0, in the Docker image): the source is never touched,
  # qpdf writes `target`. Text goes in as JSON "u:" strings through an argument array, never a shell.
  #
  # ponytail: Info dictionary only, like Extractors::Pdf; an XMP packet, when the file has one, keeps
  # its old values. Rewriting XMP means editing the packet's XML: add it when a reader needs it.
  class InfoWriter
    class Error < StandardError; end

    FIELDS = %w[ title authors description tags ].freeze
    KEYS = { "title" => "/Title", "authors" => "/Author", "description" => "/Subject", "tags" => "/Keywords" }.freeze
    TIMEOUT = 60

    def self.fields_for(book) = book.write_back_fields & FIELDS

    def self.pending(path, book, fields: fields_for(book))
      wanted = fields
      result = Extractors::Pdf.call(path)
      differing = Epub::MetadataWriter.mismatches(result, book, wanted - %w[ tags ])
      differing << "tags" if wanted.include?("tags") && result.subjects.map { Tag.normalize(_1) }.to_set != book.tags.reload.map(&:normalized_name).to_set
      differing
    ensure
      result&.cover&.fetch(:io)&.close
    end

    def self.call(source, target, book, fields: fields_for(book)) = new(source, book).write(target, fields)

    def initialize(source, book)
      @source = source.to_s
      @book = book
    end

    def write(target, fields)
      header, trailer = objects("trailer")
      trailer = trailer.fetch("trailer").fetch("value")
      info_ref = trailer["/Info"]
      info = info_ref.is_a?(String) ? objects(info_ref.delete_suffix(" R").tr(" ", ",")).last.values.first.fetch("value") : info_ref
      # qpdf wants exactly two entries: the header, then every object to update in one hash.
      changes = {}
      unless info_ref.is_a?(String)
        info_ref = "#{header.fetch('maxobjectid') + 1} 0 R"
        changes["trailer"] = { "value" => trailer.merge("/Info" => info_ref) }
      end
      # A damaged file can point at something else than a dictionary: start from an empty one.
      changes["obj:#{info_ref}"] = { "value" => merged(info.is_a?(Hash) ? info : {}, fields) }
      updates = [ header.slice("jsonversion", "pushedinheritedpageresources", "calledgetallpages", "maxobjectid"), changes ]
      Dir.mktmpdir("snugread-pdf-info") do |dir|
        update = File.join(dir, "update.json")
        File.write(update, { "qpdf" => updates }.to_json)
        # Written in our own temp dir, then copied: on Ubuntu 24.04, qpdf was denied creating the hidden temp file in the library.
        output = File.join(dir, "out.pdf")
        run("qpdf", @source, output, "--update-from-json=#{update}")
        FileUtils.cp(output, target.to_s)
      end
    end

    private

    def merged(info, fields)
      values = {
        "title" => @book.title, "description" => Extractors.plain_text(@book.description),
        "authors" => @book.book_authors.reload.includes(:author).map { _1.author.name }.join("; "),
        "tags" => @book.tags.reload.map(&:name).join(", ")
      }
      fields.each_with_object(info.dup) do |field, dict|
        value = values[field].presence
        value ? dict[KEYS.fetch(field)] = "u:#{value}" : dict.delete(KEYS.fetch(field))
      end
    end

    # [header, object] of qpdf's JSON v2 for "trailer" or "num,gen".
    def objects(selector) = JSON.parse(run("qpdf", "--json=2", "--json-key=qpdf", "--json-object=#{selector}", @source)).fetch("qpdf")

    # qpdf exits 3 when it only warned: the output is still complete.
    def run(*command)
      out, err, status = Extractors::Pdf.run(*command, timeout: TIMEOUT)
      raise Error, "qpdf failed: #{err.to_s.strip.truncate(400)}" unless status && [ 0, 3 ].include?(status.exitstatus)

      out
    end
  end
end
