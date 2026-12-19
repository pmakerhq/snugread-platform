module Extractors
  class DrmProtected < UnreadableFile
    def initialize(**interpolations) = super(:drm_protected, **interpolations)
  end
end
