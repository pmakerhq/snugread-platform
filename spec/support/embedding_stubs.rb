# Search by meaning switched on, with a stubbed embedding model that knows a few ideas in English and French.
module EmbeddingStubs
  EMBED_URL = "http://ollama.example.com:11434/api/embed".freeze
  IDEAS = [ /whal|balein|harpoon/i, /detective|murder|meurtre|enqu[êe]te/i, /elope|married|marriage|wedding|mariage/i, /mars|planet|rocket|fus[ée]e/i,
            /danc|ball\b/i, /garden|jardin|rose/i ].freeze

  def use_embeddings
    use_ai_backend(:ollama, enabled: false)
    ENV["OLLAMA_EMBED_MODEL"] = "embeddinggemma"
    Setting.instance.update!(reading_assistant: true)
    stub_embeddings
  end

  def stub_embeddings
    stub_request(:post, EMBED_URL).to_return do |request|
      { body: { embeddings: JSON.parse(request.body)["input"].map { |text| idea_vector(text) } }.to_json, headers: { "Content-Type" => "application/json" } }
    end
  end

  # Thirty-two dimensions per idea, and as many that every text shares.
  def idea_vector(text) = (IDEAS.map { text.scan(it).size.to_f } + [ 0.3 ]).flat_map { [ it ] * 32 }

  # Every text sent to the embedding model so far.
  def embedded_texts
    WebMock::RequestRegistry.instance.requested_signatures.hash.keys.select { it.uri.path == "/api/embed" }.flat_map { JSON.parse(it.body)["input"] }
  end

  # The vectors of every book, as MeaningIndexJob leaves them.
  def read_meanings
    allow_any_instance_of(MeaningIndexJob).to receive(:sleep) # rubocop:disable RSpec/AnyInstance -- it rests as long as it works
    MeaningIndexJob.perform_now
  end
end

RSpec.configure { |config| config.include EmbeddingStubs }
