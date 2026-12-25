# FTS5 row of a browsable book: rowid = books.id. Not an Active Record table to write through;
# SearchIndexJob keeps it in sync, search reads it by joining on rowid. Regular (not contentless)
# table so snippet() works.
class BookSearchEntry < ApplicationRecord
  self.primary_key = "rowid"

  METADATA = %w[ title authors series description subjects ].freeze
  # bm25 weights, in column order: title, authors, series, description, subjects, body.
  WEIGHTS = "10.0, 5.0, 5.0, 2.0, 2.0, 1.0".freeze
  # Sentinels around matches inside snippets: escaped text never contains them (control characters).
  MARK_START = "\u0002".freeze
  MARK_END = "\u0003".freeze
  # Around matches in a whole text: Unicode noncharacters, as the text of a PDF can hold control characters.
  BODY_MARK_START = "\u{FDD0}".freeze
  BODY_MARK_END = "\u{FDD1}".freeze

  class << self
    def delete_for(book_id)
      connection.exec_delete("DELETE FROM book_search_entries WHERE rowid = ?", "SQL", [ book_id ])
    end

    def indexed?(book_id) = where(rowid: book_id).exists?

    # Insert or replace the row, keeping the stored body when body is nil (metadata-only reindex).
    def replace(book_id, metadata, body: nil)
      transaction do
        if body.nil? && indexed?(book_id)
          connection.exec_update("UPDATE book_search_entries SET title = ?, authors = ?, series = ?, description = ?, subjects = ? WHERE rowid = ?",
                                 "SQL", metadata.values_at(*METADATA) + [ book_id ])
        else
          delete_for(book_id)
          connection.exec_insert("INSERT INTO book_search_entries (rowid, title, authors, series, description, subjects, body, book_id) VALUES (?, ?, ?, ?, ?, ?, ?, ?)", "SQL",
                                 [ book_id ] + metadata.values_at(*METADATA) + [ body.to_s, book_id ])
        end
      end
    end

    # Books matching an FTS expression, best first.
    def matching(books, expression)
      books.joins("JOIN book_search_entries ON book_search_entries.rowid = books.id")
           .where("book_search_entries MATCH ?", expression)
           .reorder(Arel.sql("bm25(book_search_entries, #{WEIGHTS}), books.id"))
    end

    # { book_id => snippet marked with sentinels } for the results shown. snippet() reads a book's whole
    # stored text: asked in the ranking query, SQLite computes it for every match before sorting (a
    # common word in a large library took seconds), so it only runs on the page.
    def snippets(book_ids, expression)
      return {} if book_ids.empty?

      where("book_search_entries MATCH ?", expression).where(rowid: book_ids)
        .pluck(:rowid, Arel.sql("snippet(book_search_entries, -1, '#{MARK_START}', '#{MARK_END}', '…', 12)")).to_h
    end

    # The stored text of a book with its matches between BODY_MARK_START and BODY_MARK_END, nil when it does not match. The text is column 5.
    def marked_body(book_id, expression)
      where("book_search_entries MATCH ?", expression).where(rowid: book_id)
        .pick(Arel.sql("highlight(book_search_entries, 5, char(0xFDD0), char(0xFDD1))"))
    end

    # Escaped snippet with only <mark> tags: untrusted book text never reaches the page as markup.
    def highlight(snippet)
      ERB::Util.html_escape(snippet.to_s).gsub(MARK_START, "<mark>").gsub(MARK_END, "</mark>").html_safe
    end
  end
end
