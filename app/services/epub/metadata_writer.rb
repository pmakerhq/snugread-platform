module Epub
  # Writes the metadata a user edited or a provider confirmed (Book#write_back_fields) into the OPF of an EPUB, and the uploaded
  # cover into the archive. Writes a new archive to `target`; the source is never touched. Untouched
  # entries are copied byte for byte by Epub::Package (rezip rules). User text goes in through
  # Nokogiri node APIs only, never string concatenation.
  #
  # ponytail: no EPUB writing gem (epub-maker builds archives from scratch and would not keep the
  # untouched entries byte-identical); Package already does the rezip.
  class MetadataWriter
    class Error < StandardError; end

    DC = "http://purl.org/dc/elements/1.1/".freeze
    OPF = "http://www.idpf.org/2007/opf".freeze
    FIELDS = %w[ title sort_title authors series series_position language publisher published_on description tags isbn cover ].freeze
    COVER_FORMATS = { "image/jpeg" => "jpg", "image/png" => "png", "image/webp" => "webp" }.freeze
    LEGACY_SERIES = "*[local-name()='meta'][@name='series' or substring(@name, string-length(@name) - 6) = ':series' or " \
                    "@name='series_index' or substring(@name, string-length(@name) - 12) = ':series_index']".freeze

    # Fields the file can take from this book.
    def self.fields_for(book) = book.write_back_fields & FIELDS

    def self.call(source, target, book, fields: nil)
      Package.open(source) do |package|
        new(package, book, fields).apply
        package.write(target)
      end
    end

    # Fields (among those to write) whose value in the file differs from the book.
    def self.pending(path, book, fields: fields_for(book))
      wanted = fields
      differing = mismatches(Extractors::Epub.call(path), book, wanted)
      Package.open(path) do |package|
        writer = new(package, book, wanted)
        differing << "sort_title" if wanted.include?("sort_title") && writer.file_sort_title != book.sort_title.presence
        differing << "cover" if writer.cover_differs?
      end
      differing
    end

    # Fields of `fields` where an extraction of the file disagrees with the book.
    def self.mismatches(result, book, fields)
      fields.select do |field|
        case field
        when "title" then result.title != Extractors.clean(book.title)
        when "authors" then author_keys(result.authors) != author_keys(book.book_authors.reload.map { { name: _1.author.name, role: _1.role } })
        when "series" then Series.normalize(result.series) != book.series&.normalized_name.to_s
        when "series_position" then result.series_position != book.series_position
        when "language" then result.language != Extractors.language(book.language)
        when "publisher" then result.publisher != Extractors.clean(book.publisher)
        when "published_on" then result.published_on != book.published_on
        when "description" then result.description != Extractors.plain_text(book.description)
        when "tags" then result.subjects.map { Tag.normalize(_1) }.to_set != book.tags.reload.map(&:normalized_name).to_set
        when "isbn" then result.isbn != book.isbn.presence
        end
      end
    end

    def self.author_keys(entries) = entries.map { [ Author.normalize(SortName.display_person(_1[:name])), _1[:role] ] }.uniq

    def initialize(package, book, fields = nil)
      @package = package
      @book = book
      @fields = fields || self.class.fields_for(book)
      @layout = Layout.new(package)
      @doc = Nokogiri::XML(Text.to_utf8(package.read(@layout.opf_path)).first, nil, "UTF-8", Layout::XML_OPTIONS)
      @metadata = @doc.at_xpath("//*[local-name()='metadata']") or raise Error, "no metadata in the package document"
      @epub3 = @doc.root["version"].to_s.start_with?("3")
    end

    def apply
      write_title if @fields.include?("title")
      write_sort_title if @fields.include?("sort_title")
      write_authors if @fields.include?("authors")
      write_series if @fields.intersect?(%w[ series series_position ])
      write_text("language", @book.language) if @fields.include?("language")
      write_text("publisher", @book.publisher) if @fields.include?("publisher")
      write_date if @fields.include?("published_on")
      write_text("description", @book.description) if @fields.include?("description")
      write_tags if @fields.include?("tags")
      write_isbn if @fields.include?("isbn")
      write_cover if cover?
      touch_modified if @epub3
      @package.replace(@layout.opf_path, @doc.to_xml(encoding: "UTF-8"))
    end

    def file_sort_title
      if @epub3
        title = main_title
        (title && refinements(title, "file-as").first&.text&.strip).presence
      else
        @metadata.at_xpath("*[local-name()='meta'][@name='calibre:title_sort']/@content")&.value.presence
      end
    end

    # The cover bytes the file should hold differ from the ones it holds.
    def cover_differs?
      return false unless cover?

      item = cover_item
      return true unless item&.dig(:path)

      @package.read(item[:path]).b != cover_bytes(item[:type]).b
    end

    private

    def cover? = @fields.include?("cover") && @book.cover.attached?

    # -- helpers ------------------------------------------------------------------------------

    def dc(local) = @metadata.xpath("*[local-name()='#{local}']")
    def metas = @metadata.xpath("*[local-name()='meta']")
    def refinements(node, property)
      node["id"].present? ? metas.select { _1["refines"] == "##{node['id']}" && _1["property"] == property } : []
    end

    def dc_namespace
      @dc_namespace ||= @metadata.namespace_scopes.find { _1.href == DC } || @metadata.add_namespace_definition("dc", DC)
    end

    def dc_element(local, text)
      @doc.create_element(local).tap do |node|
        node.namespace = dc_namespace
        node.content = text
      end
    end

    def meta_element(attributes, text = nil)
      element("meta", @metadata, attributes, text)
    end

    def element(name, parent, attributes = {}, text = nil)
      @doc.create_element(name, attributes).tap do |node|
        node.namespace = parent.namespace if parent.namespace
        node.content = text if text
      end
    end

    # Attribute in the OPF namespace (opf:role) for EPUB2.
    def opf_attribute(node, name, value)
      namespace = node.namespace_scopes.find { _1.href == OPF && _1.prefix } || @doc.root.add_namespace_definition("opf", OPF)
      node.set_attribute(name, value)
      node.attribute(name).namespace = namespace
    end

    # Not yet in the document: ids handed out earlier count as taken too.
    def unique_id(base)
      @issued ||= Set.new
      taken = @doc.xpath("//@id").map(&:value).to_set | @issued
      id = taken.include?(base) ? (2..).lazy.map { "#{base}-#{_1}" }.find { !taken.include?(_1) } : base
      @issued << id
      id
    end

    # Removes an element and the refinements that point at it.
    def remove(node)
      metas.each { _1.remove if node["id"].present? && _1["refines"] == "##{node['id']}" }
      node.remove
    end

    # Replaces `old` elements by what the block builds, at the place of the first one.
    def replace_group(old)
      marker = Nokogiri::XML::Comment.new(@doc, "snugread")
      old.first ? old.first.add_previous_sibling(marker) : @metadata.add_child(marker)
      old.each { remove(_1) }
      yield.each { marker.add_previous_sibling(_1) }
      marker.remove
    end

    # One value in the first dc element of that name (or the given one); blank removes them all.
    def write_text(local, value, node = dc(local).first)
      if value.blank?
        dc(local).each { remove(_1) }
      elsif node
        node.content = value
      else
        @metadata.add_child(dc_element(local, value))
      end
    end

    # -- fields -------------------------------------------------------------------------------

    # The title the extractor reads: the main one, else the first non-blank.
    def main_title
      titles = dc("title").select { _1.text.strip.present? }
      titles.find { refinements(_1, "title-type").first&.text&.strip == "main" } || titles.first || dc("title").first
    end

    def write_title = write_text("title", @book.title, main_title)

    def write_sort_title
      if @epub3
        title = main_title or return
        refinements(title, "file-as").each(&:remove)
        return if @book.sort_title.blank?

        title["id"] = unique_id("snugread-title") if title["id"].blank?
        title.add_next_sibling(meta_element({ "refines" => "##{title['id']}", "property" => "file-as" }, @book.sort_title))
      else
        metas.select { _1["name"] == "calibre:title_sort" }.each(&:remove)
        @metadata.add_child(meta_element({ "name" => "calibre:title_sort", "content" => @book.sort_title })) if @book.sort_title.present?
      end
    end

    def write_authors
      replace_group(dc("creator")) { @book.book_authors.reload.includes(:author).flat_map { creator(_1) } }
    end

    def creator(book_author)
      role = book_author.role == "author" ? "aut" : book_author.role
      node = dc_element("creator", book_author.author.name)
      if @epub3
        node["id"] = unique_id("snugread-creator")
        [ node,
          meta_element({ "refines" => "##{node['id']}", "property" => "role", "scheme" => "marc:relators" }, role),
          meta_element({ "refines" => "##{node['id']}", "property" => "file-as" }, book_author.author.sort_name) ]
      else
        opf_attribute(node, "role", role)
        opf_attribute(node, "file-as", book_author.author.sort_name)
        [ node ]
      end
    end

    def write_series
      old = metas.select { _1["property"] == "belongs-to-collection" && refinements(_1, "collection-type").first&.text&.strip.in?([ nil, "series" ]) }
      old += @metadata.xpath(LEGACY_SERIES).to_a
      replace_group(old) { series_nodes }
    end

    def series_nodes
      return [] unless @book.series

      name = @book.series.name
      position = @book.series_position_label
      nodes = []
      if @epub3
        id = unique_id("snugread-series")
        nodes << meta_element({ "property" => "belongs-to-collection", "id" => id }, name)
        nodes << meta_element({ "refines" => "##{id}", "property" => "collection-type" }, "series")
        nodes << meta_element({ "refines" => "##{id}", "property" => "group-position" }, position) if position
      end
      nodes << meta_element({ "name" => "calibre:series", "content" => name })
      nodes << meta_element({ "name" => "calibre:series_index", "content" => position }) if position
      nodes
    end

    # The date the extractor reads: publication event, else unrefined, else the first.
    def write_date
      dates = dc("date")
      node = dates.find { _1["event"] == "publication" } || dates.find { _1["event"].blank? } || dates.first
      write_text("date", @book.published_on&.iso8601, node)
    end

    def write_tags
      replace_group(dc("subject")) { @book.tags.reload.map { dc_element("subject", _1.name) } }
    end

    def write_isbn
      isbn = @book.isbn.presence
      unique = @doc.root["unique-identifier"]
      holders = dc("identifier").select { Books::Isbn.normalize(_1.text) }
      return if isbn && holders.any? { Books::Isbn.normalize(_1.text) == isbn }

      replaceable = holders.reject { _1["id"] == unique }
      if isbn.nil?
        replaceable.each { remove(_1) }
      elsif replaceable.first
        replaceable.first.content = "urn:isbn:#{isbn}"
      elsif holders.first
        holders.first.add_previous_sibling(dc_element("identifier", "urn:isbn:#{isbn}"))
      else
        @metadata.add_child(dc_element("identifier", "urn:isbn:#{isbn}"))
      end
    end

    def touch_modified
      stamp = Time.now.utc.strftime("%Y-%m-%dT%H:%M:%SZ")
      node = metas.find { _1["property"] == "dcterms:modified" }
      node ? node.content = stamp : @metadata.add_child(meta_element({ "property" => "dcterms:modified" }, stamp))
    end

    # -- cover --------------------------------------------------------------------------------

    # The manifest item the extractor reads first: cover-image property, else the EPUB2 cover meta.
    def cover_item
      items = @layout.items
      cover_id = metas.find { _1["name"] == "cover" }&.[]("content")
      items.find { _1[:properties].include?("cover-image") && _1[:path] } || items.find { _1[:id] == cover_id && _1[:path] }
    end

    def write_cover
      item = cover_item
      if item
        @package.replace(item[:path], cover_bytes(item[:type]))
      else
        add_cover_item
      end
    end

    def add_cover_item
      manifest = @doc.at_xpath("//*[local-name()='manifest']") or raise Error, "no manifest in the package document"
      directory = Pathname(@layout.opf_path).dirname
      path = directory.join("images/cover.jpg").cleanpath.to_s
      path = directory.join("images/snugread-cover.jpg").cleanpath.to_s if @package.include?(path)
      id = unique_id("cover-image")
      attributes = { "id" => id, "href" => Pathname(path).relative_path_from(directory).to_s, "media-type" => "image/jpeg" }
      attributes["properties"] = "cover-image" if @epub3
      manifest.add_child(element("item", manifest, attributes))
      @metadata.add_child(meta_element({ "name" => "cover", "content" => id })) unless @epub3
      @package.add(path, cover_bytes("image/jpeg"))
    end

    # The uploaded image in the media type of the cover entry; sniffed again, never trusted.
    def cover_bytes(type)
      upload = @book.cover.download.b
      sniffed = Marcel::MimeType.for(StringIO.new(upload))
      raise Error, "unsupported cover image: #{sniffed}" unless COVER_FORMATS.key?(sniffed)
      return upload if sniffed == type

      format = COVER_FORMATS[type] or raise Error, "unsupported cover type in the EPUB: #{type}"
      Vips::Image.new_from_buffer(upload, "").write_to_buffer(".#{format}")
    end
  end
end
