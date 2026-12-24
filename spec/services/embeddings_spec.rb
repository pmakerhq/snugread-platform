require "rails_helper"

RSpec.describe Embeddings do
  before { use_embeddings }

  def cosine(one, other) = described_class.cosines([ one ], [ other ]).first.first

  it "is available with an Ollama server and a model for it" do
    expect(described_class).to be_available
    ENV.delete("OLLAMA_EMBED_MODEL")
    expect(described_class).not_to be_available
    ENV.update("OLLAMA_EMBED_MODEL" => "embeddinggemma", "OLLAMA_URL" => nil)
    expect(described_class).not_to be_available
  end

  it "gives close vectors to texts that mean the same, whatever the language" do
    whale, french, murder = described_class.call([ "A whale", "Une baleine", "A murder" ])

    expect(cosine(whale, french)).to be_within(0.01).of(1)
    expect(cosine(whale, murder)).to be < 0.2
    expect(described_class.call([ "A whale" ]).first).to eq(whale)
  end

  it "compares like the plain formula" do
    random = Random.new(1)
    vectors, others = [ 7, 3 ].map { |count| Array.new(count) { Array.new(48) { random.rand - 0.5 } } }
    expected = vectors.map { |one| others.map { |other| one.zip(other).sum { _1 * _2 } / Math.sqrt(one.sum { it**2 } * other.sum { it**2 }) } }

    described_class.cosines(vectors.map { described_class.pack(it) }, others.map { described_class.pack(it) }).flatten.zip(expected.flatten) do |got, wanted|
      expect(got).to be_within(0.01).of(wanted)
    end
    expect(described_class.cosines([], others)).to eq([])
  end

  it "sends the beginning of a long text only" do
    described_class.call([ "a" * 5_000 ])
    expect(embedded_texts.first.length).to eq(described_class::MAX_CHARACTERS)
  end

  it "raises a temporary error when Ollama is down, answers nonsense or lacks the model" do
    stub_request(:post, EmbeddingStubs::EMBED_URL).to_timeout
    expect { described_class.call([ "x" ]) }.to raise_error(Enrichment::TemporaryError)

    [ "<html>", "{}", { embeddings: [] }.to_json, { embeddings: [ [ 0, 0 ] ] }.to_json ].each do |body|
      stub_request(:post, EmbeddingStubs::EMBED_URL).to_return(body:)
      expect { described_class.call([ "x" ]) }.to raise_error(Enrichment::TemporaryError), body
    end

    stub_request(:post, EmbeddingStubs::EMBED_URL).to_return(status: 404, body: "{}")
    expect { described_class.call([ "x" ]) }.to raise_error(described_class::UnknownModel)
  end

  it "remembers a question, and leaves a server that is down alone for a minute" do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    2.times { described_class.question("whale") }
    expect(a_request(:post, EmbeddingStubs::EMBED_URL)).to have_been_made.once

    down = stub_request(:post, EmbeddingStubs::EMBED_URL).with(body: /murder/).to_timeout
    2.times { expect { described_class.question("murder") }.to raise_error(Enrichment::TemporaryError) }
    expect(down).to have_been_requested.once

    stub_embeddings
    travel 2.minutes
    expect(described_class.question("murder")).to be_present
  end
end
