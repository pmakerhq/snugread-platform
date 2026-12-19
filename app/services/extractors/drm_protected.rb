module Extractors
  class DrmProtected < UnreadableFile
    def initialize(key = :drm_protected, **interpolations) = super
  end
end
