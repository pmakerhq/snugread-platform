module Epub
  # A defect found by Epub::Diagnosis, or a fix made by Epub::Repair (then `detail` says what was done).
  Issue = Data.define(:code, :entry, :detail) do
    # Back from the JSON stored on EpubRepair.
    def self.wrap(list) = Array(list).map { _1.is_a?(self) ? _1 : new(**_1.to_h.symbolize_keys.slice(:code, :entry, :detail)) }
  end
end
