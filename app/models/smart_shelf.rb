# Built-in views over the library, defined in code: nothing to configure, nothing stored.
class SmartShelf
  RECENT_DAYS = 30

  attr_reader :key, :icon

  def self.all = REGISTRY.values
  def self.find!(key) = REGISTRY.fetch(key.to_s) { raise ActiveRecord::RecordNotFound, "unknown shelf #{key}" }

  def initialize(key, icon:, &relation)
    @key = key
    @icon = icon
    @relation = relation
  end

  def name = I18n.t("shelves.#{key}.name")
  def description = I18n.t("shelves.#{key}.description", count: RECENT_DAYS)
  def empty_title = I18n.t("shelves.#{key}.empty")
  def relation = @relation.call
  def to_param = key

  def counts
    %i[ books_count series_count ].zip(relation.reorder(nil).pick(Arel.sql("COUNT(*)"), Arel.sql("COUNT(DISTINCT books.series_id)"))).to_h
  end

  # Series where a volume number is missing: over whole-number positions, the highest is above their count.
  # Fractional and unnumbered volumes are ignored; a lone volume 1 is complete, a series starting at 2 is not.
  def self.incomplete_series_ids
    Book.browsable.where.not(series_id: nil).where("books.series_position = CAST(books.series_position AS INTEGER)")
        .group(:series_id).having("MAX(books.series_position) > COUNT(DISTINCT books.series_position)").select(:series_id)
  end

  REGISTRY = [
    new("no_cover", icon: "photo") { Book.browsable.where.missing(:cover_attachment).sorted_by("title") },
    new("incomplete_series", icon: "rectangle-stack") { Book.browsable.where(series_id: incomplete_series_ids).reorder(Arel.sql(BookFilter::SERIES_ORDER)) },
    new("recently_added", icon: "clock") { Book.browsable.where(created_at: RECENT_DAYS.days.ago..).sorted_by("added") }
  ].index_by(&:key).freeze
end
