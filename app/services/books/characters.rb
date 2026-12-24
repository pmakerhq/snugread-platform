module Books
  # The names a user has met in a book, and where. Earlier volumes of the series count when the user finished them.
  # Everything comes from Books::ReadText: a name or a passage further on does not exist here.
  class Characters
    # section: title of the chapter, page: number in a PDF.
    Passage = Data.define(:book, :section, :page, :text)

    attr_reader :book

    def initialize(book:, user:)
      @book = book
      @user = user
      @volumes = ReadText.earlier_volumes(book:, user:) << ReadText.new(book:, user:)
    end

    # Names of this book worth listing, the most mentioned first.
    def names = names_in(@volumes.last).select(&:listed)

    # Those of the earlier volumes only.
    def earlier_names
      here = names_in(@volumes.last).flat_map(&:spellings).to_set
      @volumes[...-1].flat_map { |volume| names_in(volume).select(&:listed) }
                     .reject { |name| name.spellings.any? { here.include?(_1) } }.uniq(&:label).sort_by { -_1.mentions }
    end

    # The person a selection means: "Elizabeth’s" is Elizabeth Bennet. Any other text stands for itself.
    # nil when nothing is left of it.
    def find(text)
      wanted = Names.clean(text)
      return if wanted.blank? || wanted.length > AssistantRequest::MAX_NAME_LENGTH

      @volumes.reverse.filter_map { Names.find(names_in(_1), wanted) }.first ||
        Names::Name.new(label: wanted, full: nil, spellings: [ wanted ], mentions: nil, recent: false, shared: [], listed: false)
    end

    # Every passage that mentions this name, first appearance first.
    def passages(label)
      name = find(label) or return []

      @volumes.flat_map do |volume|
        spellings = name.spellings | (Names.find(names_in(volume), name.label)&.spellings || [])
        pattern = Passages.pattern(spellings)
        volume.prose.flat_map do |section|
          Passages.new(section.text, pattern).call.map { Passage.new(book: volume.book, section: section.title, page: section.href[/\Apage=(\d+)\z/, 1]&.to_i, text: _1) }
        end
      end
    end

    # Those who share this name, and the names it is shared under: [ "Mr. Bennet", ... ] for "Bennet".
    def relatives(name)
      all = @volumes.flat_map { names_in(_1) }
      (name.shared + all.select { _1.shared.include?(name.label) }.map(&:label)).uniq
    end

    # What the user asked the assistant about a name, nil while it is off.
    def request(name) = (@user.assistant_requests.find_by(book: @book, name: name.label) if Setting.reading_assistant?)

    # Marks the name in a passage: [ [ text, whether it is the name ] ].
    def self.mark(text, name)
      pattern = Passages.pattern(name.spellings)
      text.split(/(#{pattern.source})/).reject(&:empty?).map { [ _1, _1.match?(/\A#{pattern.source}\z/) ] }
    end

    # All the text the names and passages come from.
    def text = @text ||= @volumes.map(&:text).join("\n")

    private

    # Reading the names of a long novel takes a second. The key is the text itself, and a number to raise when Names changes.
    def names_in(volume)
      @names ||= {}
      @names[volume.book.id] ||= begin
        texts = volume.prose.map(&:text)
        digest = texts.each_with_object(Digest::SHA256.new) { |text, sum| sum << text << "\0" }.hexdigest
        about = { language: volume.book.language, except: volume.book.authors.map(&:name).sort }
        Rails.cache.fetch([ "books/names/1", about.to_json, digest ], expires_in: 30.days) { Names.new(texts, **about).call }
      end
    end
  end
end
