# A client may name the record it creates with a UUID of its own, unique per user: sending the same create again
# (the answer was lost) returns the first record instead of making a duplicate.
module ClientCreated
  extend ActiveSupport::Concern

  UUID = /\A\h{8}(-\h{4}){3}-\h{12}\z/

  included do
    normalizes :uuid, with: ->(uuid) { uuid.strip.downcase.presence }
    validates :uuid, format: { with: UUID }, allow_nil: true
  end

  class_methods do
    def create_once!(uuid: nil, **attributes)
      return create!(attributes) if uuid.blank?

      find_or_create_by!(uuid: uuid) { |record| record.assign_attributes(attributes) }
    end

    # The web reader names what it made offline by its UUID, before and after it reaches the server.
    def find_by_reference!(reference)
      reference.to_s.match?(UUID) ? find_by!(uuid: reference.downcase) : find(reference)
    end
  end
end
