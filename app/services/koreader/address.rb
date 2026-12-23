module Koreader
  # The address to type in KOReader, which adds the paths of the protocol to it.
  class Address
    LOCAL_HOSTS = [ *Snugread::PublicUrl::LOCAL_HOSTS, "::1", "0.0.0.0" ].freeze

    def initialize(request)
      @origin = URI(Snugread::PublicUrl.current&.to_s || request.base_url)
    end

    def to_s = "#{@origin}/koreader"

    # Another device cannot reach it.
    def local? = @origin.hostname.in?(LOCAL_HOSTS)
  end
end
