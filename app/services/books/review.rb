module Books
  # The review queue's two answers to an AI suggestion (Book#ai_suggestion).
  module Review
    # Suggestion keys and the edit form fields they fill.
    FORM_FIELDS = { "title" => :title, "series" => :series_name, "series_position" => :series_position,
                    "language" => :language, "isbn" => :isbn, "publisher" => :publisher }.freeze

    module_function

    # An admin edit, through the edit form: the values are locked, written into the file and the file
    # is organized. Values the AI had already set become the admin's. False when the form refuses them.
    def accept(book)
      suggestion = book.ai_suggestion or return false
      guessed = ai_fields(book)
      form = prefill(MetadataForm.new(book), suggestion)
      return false unless form.save

      kept = ai_fields(book.reload) & guessed
      book.write_back_requested = true if kept.any?
      book.update!(ai_suggestion: nil, locked_fields: book.locked_fields | kept,
                   metadata_sources: book.metadata_sources.merge(kept.index_with("user")))
      BookVerificationJob.perform_later(book)
      true
    end

    # The suggestion is dropped, and so are the values the AI had set on its own: the title goes back to
    # the file name, the other fields to blank, for the next lookup or an admin to fill.
    def reject(book)
      guessed = ai_fields(book)
      book.transaction do
        book.with_history("user", guessed) do
          guessed.each { clear(book, _1) }
          sources = book.metadata_sources.except(*guessed)
          sources["title"] = "path" if guessed.include?("title")
          book.update!(ai_suggestion: nil, metadata_sources: sources)
        end
      end
      BookVerificationJob.perform_later(book)
    end

    # Where the file goes once the suggestion is accepted; nil when its library is read-only and the file stays put.
    def new_path(book)
      return unless book.organizable?

      suggestion = book.ai_suggestion
      attributes = book.layout_attributes
      BookLayout.relative_path(**attributes, title: suggestion["title"].presence || attributes[:title],
                                             author: Array(suggestion["authors"]).first || attributes[:author],
                                             series: suggestion["series"].presence || attributes[:series],
                                             series_position: suggestion["series_position"].presence || attributes[:series_position])
    end

    # The edit form with the suggested values in place of the current ones; the form itself.
    def prefill(form, suggestion)
      return false if suggestion.blank?

      FORM_FIELDS.each { |key, field| form.public_send("#{field}=", suggestion[key]) if suggestion[key].present? }
      form.authors = suggestion["authors"].map { { name: _1, role: "author" } } if suggestion["authors"].present?
      form
    end

    def ai_fields(book) = book.metadata_sources.select { |_, source| source == "ai" }.keys

    def clear(book, field)
      case field
      when "authors" then book.book_authors.destroy_all
      when "series" then book.series = nil
      when "title" then book.title = File.basename(book.relative_path, ".*")
      else book[field] = nil if book.has_attribute?(field)
      end
    end
  end
end
