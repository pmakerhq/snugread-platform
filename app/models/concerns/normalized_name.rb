# Shared by Author, Series and Tag: one row per normalized name (case, accents and spacing
# ignored), looked up or created race-safely.
module NormalizedName
  extend ActiveSupport::Concern

  included do
    before_validation { self.normalized_name = self.class.normalize(name) }

    validates :name, :normalized_name, presence: true
    validates :normalized_name, uniqueness: true
  end

  class_methods do
    def normalize(name) = I18n.transliterate(name.to_s).downcase.squish

    # Unique indexes guard concurrent imports: on a lost race, look the row up again.
    def for_name(name, **attributes)
      find_by(normalized_name: normalize(name)) || create!(name: name.to_s.squish, **attributes)
    rescue ActiveRecord::RecordNotUnique
      find_by!(normalized_name: normalize(name))
    end
  end
end
