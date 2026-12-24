require "net/http"

# Turns texts into vectors: two texts that mean the same thing get vectors that point the same way, across words
# and languages. Computed by a model of the admin's own Ollama server (OLLAMA_URL and OLLAMA_EMBED_MODEL), never by
# a cloud service: docs/decisions/0011-search-by-meaning.md. Only a client: it never picks the text, and callers
# check Setting.search_by_meaning?.
#
# A vector is a string of signed bytes, one per dimension, scaled so that its length is SCALE: the product of two of
# them, over SCALE², is their cosine. A number above 127 is cut, which takes a dimension that holds more than a quarter of
# the length: rare with the hundreds of dimensions of these models.
module Embeddings
  SCALE = 500.0
  # Longer texts cost more and say less: a vector is an average.
  MAX_CHARACTERS = 2_000
  # A question has a reader waiting; it is shorter than loading the model from a slow disk, the next one will do.
  QUESTION_TIMEOUT = 15
  TIMEOUT = 300

  # After a question it did not answer, Ollama is left alone this long: nobody waits for a server that is down.
  PAUSE = 1.minute
  DOWN = "embeddings/down".freeze

  # Ollama does not have the model.
  class UnknownModel < Enrichment::TemporaryError; end

  module_function

  def model = ENV["OLLAMA_EMBED_MODEL"].presence
  def available? = ENV["OLLAMA_URL"].present? && model.present?

  # One vector per text. Raises Enrichment::TemporaryError when Ollama does not answer with that.
  def call(texts, timeout: TIMEOUT)
    response = post({ model:, input: texts.map { it.first(MAX_CHARACTERS) }, truncate: true }, timeout)
    raise UnknownModel, model if response.is_a?(Net::HTTPNotFound)
    raise Enrichment::TemporaryError, "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    vectors = JSON.parse(response.body)["embeddings"]
    raise Enrichment::TemporaryError, "no vectors" unless vectors.is_a?(Array) && vectors.size == texts.size

    vectors.map { pack(it) }
  rescue JSON::ParserError, *Enrichment::Http::NETWORK_ERRORS => e
    raise Enrichment::TemporaryError, e.class.name
  end

  # What a reader typed; asked again for the next page or by the back button.
  def question(text)
    Rails.cache.fetch([ "embeddings", model, Digest::SHA256.hexdigest(text) ], expires_in: 1.hour) do
      raise Enrichment::TemporaryError, "did not answer a moment ago" if Rails.cache.exist?(DOWN)

      call([ text ], timeout: QUESTION_TIMEOUT).first
    rescue Enrichment::TemporaryError
      Rails.cache.write(DOWN, true, expires_in: PAUSE, unless_exist: true)
      raise
    end
  end

  def pack(numbers)
    length = Math.sqrt(numbers.sum { it * it })
    raise Enrichment::TemporaryError, "empty vector" if length.zero?

    numbers.map { (it * SCALE / length).round.clamp(-127, 127) }.pack("c*")
  end

  # Cosine of each of the vectors with each of the others: [ [ v1·o1, v1·o2 ], [ v2·o1, v2·o2 ] ].
  # libvips, there for the covers, multiplies the rows of an image by a matrix: 20,000 vectors in 12 ms where Ruby takes
  # 100, and without another native dependency. Here a vector is a pixel and its dimensions are the bands.
  def cosines(vectors, others)
    return [] if vectors.empty? || others.empty?

    size = others.first.bytesize
    matrix = Vips::Image.new_from_array(others.map { |other| other.unpack("c*").map { it / (SCALE * SCALE) } })
    pixels = Vips::Image.new_from_memory(vectors.join, vectors.size, 1, size, :char)
    pixels.recomb(matrix).write_to_memory.unpack("f*").each_slice(others.size).to_a
  end

  def post(payload, timeout)
    uri = URI.join(ENV.fetch("OLLAMA_URL"), "/api/embed")
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 5, read_timeout: timeout) do |http|
      http.post(uri.path, payload.to_json, "Content-Type" => "application/json")
    end
  end
  private_class_method :post
end
