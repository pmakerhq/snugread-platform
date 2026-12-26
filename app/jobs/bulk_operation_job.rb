# Runs a BulkOperation book by book: each book in its own transaction, so one failure neither stops
# nor rolls back the others. Re-running is safe, every action is idempotent.
class BulkOperationJob < ApplicationJob
  queue_as :requested

  # A book that cannot take the action; the message is shown to the user.
  class Refused < StandardError; end

  def perform(operation)
    @operation = operation
    I18n.with_locale(operation.user.locale.presence || I18n.default_locale) do
      return refuse_all unless operation.permitted?

      start
      @organize = []
      operation.book_ids.each_with_index { |id, index| process(id, index) }
      ActiveJob.perform_all_later(@organize.map { BookOrganizeJob.new(it) })
      finish(:completed)
    end
  rescue StandardError
    finish(:failed) if operation && !operation.finished?
    raise
  end

  private
    attr_reader :operation

    def start
      operation.update!(status: :running, succeeded_count: 0, failed_count: 0, failures: [], finished_at: nil)
      broadcast
    end

    def finish(status)
      operation.update!(status: status, finished_at: Time.current)
      broadcast
    end

    def refuse_all
      operation.update!(failures: [ { book_id: nil, title: nil, error: I18n.t("bulk_operations.errors.not_allowed") } ], failed_count: operation.book_ids.size)
      finish(:failed)
    end

    def process(id, index)
      book = books[id]
      return record_success if book.nil? && operation.action == "remove_from_library"
      return record_failure(id, nil, I18n.t("bulk_operations.errors.gone")) unless book

      book.defer_organize = true
      # The AI call, or the copy of a file to another disk, can take a minute: never inside a transaction holding the database.
      operation.action.in?(%w[ identify move_to_library ]) ? apply(book, index) : Book.transaction { apply(book, index) }
      @organize << book if organize?(book)
      record_success
    rescue Refused, ActiveRecord::RecordInvalid, FileBackups::Error, SystemCallError, ArgumentError => e
      record_failure(id, book&.title.presence || book&.relative_path, e.message)
    end

    def books = @books ||= operation.books.index_by(&:id)

    def apply(book, index)
      case operation.action
      when "set_series" then edit(book) { it.series_name = param(:series_name).to_s.squish; it.series_position = (index + 1).to_s if param(:number) == "1" }
      when "set_authors" then edit(book) { it.authors = authors_param }
      when "add_author" then edit(book) { |form| form.authors += authors_param.reject { |new| form.authors.any? { Author.normalize(it[:name]) == Author.normalize(new[:name]) } } }
      when "set_language" then edit(book) { it.language = param(:language).to_s.strip.downcase }
      when "add_tags" then edit(book) { |form| form.subjects += tags_param }
      when "remove_tags" then edit(book) { |form| form.subjects = form.subjects.reject { |tag| tags_param.any? { Tag.normalize(it) == Tag.normalize(tag) } } }
      when "identify" then identify(book)
      when "add_to_collection" then add_to_collection(book)
      when "move_to_library" then move(book)
      when "remove_from_library" then remove(book)
      end
    end

    # Same path as the edit form: values are locked, the organizer triggers follow.
    def edit(book)
      form = Books::MetadataForm.new(book)
      yield form
      raise Refused, form.errors.full_messages.to_sentence unless form.save
    end

    def add_to_collection(book)
      collection = operation.user.collections.find_by(id: param(:collection_id)) or raise Refused, I18n.t("bulk_operations.errors.collection_gone")
      raise Refused, I18n.t("bulk_operations.errors.not_available") unless Book.browsable.exists?(book.id)

      collection.add(book)
    end

    # A dry run: the answer waits in the review queue with the path the file would move to; nothing
    # on the book changes until an admin accepts it there.
    def identify(book)
      raise Refused, I18n.t("bulk_operations.errors.ai_off") unless Setting.ai_identification?

      Enrichment::Run.suggest(book)
    rescue Enrichment::Run::NoAnswer
      raise Refused, I18n.t("bulk_operations.errors.no_answer")
    rescue Refused
      raise
    rescue StandardError => e
      Rails.logger.warn("BulkOperationJob: identify book #{book.id}: #{e.class}: #{e.message.truncate(200)}")
      raise Refused, I18n.t("bulk_operations.errors.ai_unavailable")
    end

    def move(book)
      library = Library.find_by(id: param(:library_id)) or raise Refused, I18n.t("bulk_operations.errors.move.library_gone")
      Books::LibraryMove.call(book.reload, library) # it may have changed since the operation started
    rescue Books::LibraryMove::Refused => e
      raise Refused, e.message
    rescue ActiveRecord::RecordNotFound
      raise Refused, I18n.t("bulk_operations.errors.gone")
    end

    def remove(book)
      Trash.move!(book, by: operation.user)
    rescue Trash::Refused => e
      raise Refused, e.message
    end

    def organize?(book)
      # A managed library keeps its own layout; a file moved to an external one keeps its path.
      return book.library.managed? && book.organizable? if operation.action == "move_to_library"

      operation.action != "remove_from_library" && book.organizable? &&
        (book.saved_changes.keys.intersect?(Book::LAYOUT_COLUMNS) || book.metadata_changes.include?("authors"))
    end

    # Each book updates the summary page: the counts and the bar move as the job goes.
    def record_success
      operation.increment!(:succeeded_count)
      broadcast
    end

    def record_failure(book_id, title, error)
      operation.update!(failed_count: operation.failed_count + 1, failures: operation.failures + [ { book_id:, title:, error: } ])
      broadcast
    end

    def broadcast
      Turbo::StreamsChannel.broadcast_replace_to [ operation.user, :bulk_operations ], target: ActionView::RecordIdentifier.dom_id(operation),
                                                  partial: "bulk_operations/summary", locals: { bulk_operation: operation }
    end

    def param(key) = operation.params[key.to_s]
    def tags_param = param(:tags).to_s.split(",").map(&:squish).compact_blank.uniq { Tag.normalize(it) }
    def authors_param = param(:authors).to_s.split(/[;\n]/).map(&:squish).compact_blank.uniq { Author.normalize(it) }.map { { name: it, role: "author" } }
end
