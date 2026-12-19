# Markdown export of one user's annotations for a book. Notes and excerpts come from the reader, so every
# Markdown control character in them is escaped.
class AnnotationMarkdown
  ESCAPED = /([\\`*_{}\[\]()#+\-.!|<>~&])/

  def initialize(book:, annotations:)
    @book = book
    @annotations = annotations
  end

  def to_s
    [ header, *@annotations.map { |annotation| entry(annotation) } ].join("\n\n") + "\n"
  end

  def filename = "#{@book.sort_title.to_s.parameterize.presence || "book"}-annotations.md"

  private
    def header
      authors = @book.authors.map(&:name).join(", ")
      [ "# #{escape(title)}", (escape(authors) if authors.present?) ].compact.join("\n\n")
    end

    def title = @book.title.presence || File.basename(@book.relative_path, ".*")

    def entry(annotation)
      [
        ("## #{escape(annotation.chapter)}" if annotation.chapter),
        annotation.text.lines.map { |line| "> #{escape(line.chomp)}".rstrip }.join("\n"),
        ("#{I18n.t("annotations.markdown.note")}: #{escape(annotation.note).gsub(/\R/, "  \n")}" if annotation.note.present?),
        "#{I18n.t("annotations.markdown.color")}: #{I18n.t("annotations.colors.#{annotation.color}")}"
      ].compact.join("\n\n")
    end

    def escape(text) = text.to_s.gsub(ESCAPED, '\\\\\1')
end
