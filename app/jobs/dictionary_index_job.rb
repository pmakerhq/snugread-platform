# Indexes the dictionaries dropped in storage/dictionaries since the last time, and forgets the ones that left.
class DictionaryIndexJob < ApplicationJob
  queue_as :search
  limits_concurrency to: 1, key: "dictionaries"

  def perform
    dictionaries = Dictionaries.all
    dictionaries.each { _1.index! if _1.state == :waiting }

    return unless Dictionaries::Index.root.directory?

    kept = dictionaries.map(&:digest)
    Dictionaries::Index.root.children.each { _1.delete if kept.exclude?(_1.basename.to_s.split(".").first) || _1.extname == ".tmp" }
  end
end
