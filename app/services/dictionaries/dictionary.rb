module Dictionaries
  # One StarDict dictionary on disk and its index.
  class Dictionary
    attr_reader :name, :words, :language, :digest

    # nil for a file that is not a dictionary description, or that leads out of the dictionaries folder.
    def self.open(ifo)
      stardict = Stardict.new(ifo)
      new(stardict) if stardict.description?
    rescue SystemCallError
      nil
    end

    def initialize(stardict)
      @stardict = stardict
      @name = stardict.name
      @words = stardict.words
      folder = stardict.path.relative_path_from(Dictionaries.root).each_filename.first
      @language = folder if Book::LANGUAGES.include?(folder)
      @digest = Digest::SHA256.hexdigest([ Index::VERSION, @language, *stardict.fingerprint ].join("\0")).first(32)
    end

    # :waiting to be indexed, :ready, or :unreadable (see error).
    def state
      return :ready if index_path.file?

      error_path.file? ? :unreadable : :waiting
    end

    def ready? = state == :ready

    # Why it cannot be used, a key of dictionaries.errors.
    def error = (error_path.read if state == :unreadable)

    def serves?(language) = @language.nil? || language.blank? || language.downcase.split(/[-_]/).first == @language

    # [ [ headword, html ] ] of the entries for the first spelling that has any, then of the nearest inflected form.
    def lookup(spellings)
      entries = Index.open(index_path, language: @language) do |index|
        spellings.lazy.map { index.exact(_1) }.find(&:any?) || spellings.lazy.map { index.inflected(_1) }.find(&:any?)
      end
      entries.to_a.filter_map do |headword, offset, size|
        html = Article.new(@stardict.article(offset, size), types: @stardict.types).to_html
        [ headword, html ] if html.present?
      end
    end

    def index!
      Index.build(index_path, @stardict, language: @language)
    rescue Unreadable => e
      error_path.write(e.key)
    end

    def index_path = Index.root.join("#{@digest}.sqlite3")
    def error_path = Index.root.join("#{@digest}.error")
  end
end
