# FTS5 row of a highlight: rowid = annotations.id. Written by Annotation when its text or note changes, never
# through Active Record.
class AnnotationSearchEntry < ApplicationRecord
  self.primary_key = "rowid"

  class << self
    def replace(annotation)
      transaction do
        delete_for(annotation.id)
        connection.exec_insert("INSERT INTO annotation_search_entries (rowid, text, note) VALUES (?, ?, ?)", "SQL",
                               [ annotation.id, annotation.text, annotation.note.to_s ])
      end
    end

    def delete_for(annotation_id)
      connection.exec_delete("DELETE FROM annotation_search_entries WHERE rowid = ?", "SQL", [ annotation_id ])
    end

    # Annotations whose text and note hold every term of an FTS expression (Search::Query).
    def matching(annotations, expression)
      annotations.where("annotations.id IN (SELECT rowid FROM annotation_search_entries WHERE annotation_search_entries MATCH ?)", expression)
    end

    # { annotation id => [ text, note ] } with the matches between the sentinels of BookSearchEntry.
    def marked(annotation_ids, expression)
      marks = "'#{BookSearchEntry::MARK_START}', '#{BookSearchEntry::MARK_END}'"
      where("annotation_search_entries MATCH ?", expression).where(rowid: annotation_ids)
        .pluck(:rowid, Arel.sql("highlight(annotation_search_entries, 0, #{marks})"), Arel.sql("highlight(annotation_search_entries, 1, #{marks})"))
        .to_h { |id, text, note| [ id, [ text, note ] ] }
    end
  end
end
