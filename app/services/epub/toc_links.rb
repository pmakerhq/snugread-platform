module Epub
  # Judges the links of the table of contents (NCX `content@src`, EPUB3 nav `a@href`): does the
  # target file exist, is the #fragment in it? Case and percent-encoding mismatches are resolved
  # when exactly one archive entry matches.
  class TocLinks
    # status: :ok, :external, :fixable (right file under another spelling), :bad_fragment, :missing.
    Check = Data.define(:status, :target, :fragment)
    HTML_ENTRY = /\.(x?html?)\z/i

    def initialize(layout)
      @layout = layout
      @package = layout.package
      @by_key = @package.names.group_by { key(_1) }
      @ids = {}
    end

    def check(href, from:)
      href = href.to_s.strip
      path, fragment = href.split("#", 2)
      return Check.new(:external, nil, nil) if href.empty? || path&.match?(%r{\A[a-z][a-z0-9+.-]*:}i)

      target = path.blank? ? from : @layout.find(path, from:)
      status = :ok
      unless target
        target = spelled_differently(path, from)
        return Check.new(:missing, nil, fragment) unless target

        status = :fixable
      end
      fragment = fragment.presence
      status = :bad_fragment if fragment && !id?(target, fragment)
      Check.new(status, target, fragment)
    end

    # href that points at `target` from `from`, percent-encoded.
    def href_for(target, from, fragment: nil)
      relative = Pathname(target).relative_path_from(Pathname(from).dirname).to_s
      href = relative.split("/").map { ERB::Util.url_encode(_1) }.join("/")
      fragment ? "#{href}##{fragment}" : href
    end

    private

    def spelled_differently(path, from)
      joined = Pathname(from).dirname.join(path.delete_prefix("/")).cleanpath.to_s
      matches = @by_key[key(joined)]
      matches.first if matches&.one?
    end

    def key(name) = URI::DEFAULT_PARSER.unescape(URI::DEFAULT_PARSER.unescape(name)).downcase

    def id?(target, fragment)
      return true unless target.match?(HTML_ENTRY)

      ids = (@ids[target] ||= ids_of(target))
      ids.nil? || ids.include?(URI::DEFAULT_PARSER.unescape(fragment))
    end

    # nil when the document cannot be read (too large): the fragment is then not judged.
    def ids_of(target)
      doc = @layout.parse(@package.read(target))
      doc.xpath("//@id | //*[local-name()='a']/@name").to_set(&:value)
    rescue Package::TooLarge
      nil
    end
  end
end
