# Markdown export of one user's annotations, of a book or of several, in the order given (grouped by book). Notes and
# excerpts come from the reader, so what means something in Markdown is escaped in them, and nothing else: the file is
# also read as it is.
class AnnotationMarkdown
  ANYWHERE = /[\\`*_\[\]#|<>~&$^]/
  # Lists, rules and underlined titles.
  LINE_START = /\A(\d*)([-+=.)])/

  def initialize(annotations:, book: nil)
    @book = book
    @annotations = annotations
  end

  def to_s
    books = @annotations.chunk_while { |one, other| one.book_id == other.book_id }.map { |annotations| section(annotations.first.book, annotations) }
    books = [ header(@book) ] if books.empty? && @book
    books.join("\n\n") + "\n"
  end

  def filename = @book ? "#{@book.sort_title.to_s.parameterize.presence || "book"}-annotations.md" : "snugread-highlights.md"

  private
    def section(book, annotations)
      chapters = [ nil, *annotations.map(&:chapter) ]
      [ header(book), *annotations.each_with_index.map { |annotation, index| entry(annotation, new_chapter: annotation.chapter != chapters[index]) } ].join("\n\n")
    end

    def header(book)
      authors = book.authors.map(&:name).join(", ")
      [ "# #{escape(title(book).squish)}", (escape(authors.squish) if authors.present?) ].compact.join("\n\n")
    end

    def title(book) = book.title.presence || File.basename(book.relative_path, ".*")

    def entry(annotation, new_chapter:)
      [
        ("## #{escape(annotation.chapter.to_s.squish)}" if new_chapter && annotation.chapter),
        lines(annotation.text).map { |line| "> #{line}".rstrip }.join("\n"),
        ("#{I18n.t("annotations.markdown.note")}: #{lines(annotation.note).join("  \n")}" if annotation.note.present?),
        "#{I18n.t("annotations.markdown.color")}: #{I18n.t("annotations.colors.#{annotation.color}")}"
      ].compact.join("\n\n")
    end

    # Without the indentation of the book's source: four spaces would make a block of code.
    def lines(text) = text.split(/\R/).map { |line| escape(line.strip) }

    def escape(text) = text.to_s.gsub(ANYWHERE) { "\\#{it}" }.sub(LINE_START, '\1\\\\\2')
end
