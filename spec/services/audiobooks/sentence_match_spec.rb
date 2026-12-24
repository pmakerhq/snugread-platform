require "rails_helper"

RSpec.describe Audiobooks::SentenceMatch, :library_roots do
  let(:book) { started_book }
  let(:sentences) { described_class.sentences(book) }

  # What a server hears: segments of a few seconds, one word a second.
  def heard(text, from: 0.0, words: 12)
    text.split.each_slice(words).with_index.map { |slice, index| { "start" => from + (index * words), "end" => from + (index * words) + slice.size, "text" => slice.join(" ") } }
  end

  def text_of(place) = sentences.find { (_1.start - place).abs < 1e-6 }.words.join(" ")

  it "covers each section from its start to its end" do
    expect(sentences.first.start).to eq(0)
    expect(sentences.last.end).to be_within(1e-9).of(1)
    expect(sentences.each_cons(2)).to all(satisfy { |a, b| (a.end - b.start).abs < 1e-9 })
  end

  it "times the sentences in spite of misheard names, and leaves out the ones not read" do
    spoken = "This is a recording. Chapter two. Mr. Darcie danced only once with Mrs. Hearst. Everybody hoped that he would never come there again. " \
             "Elizabeth Bennett had been obliged by the scarcity of gentlemen to sit down for two dances. Mister Darcy looked for a moment at Elizabeth"
    found = described_class.new(sentences).call(heard(spoken, from: 100.0))

    expect(found.map { |_, start, _| text_of(start) }.first(3)).to match([ /\Amr darcy danced/, /\Aeverybody hoped/, /\Aelizabeth bennet had/ ])
    expect(found.map(&:first).first(3)).to match([ be_within(3).of(106), be_within(1.5).of(114), be_within(1.5).of(123) ])
    expect(found.map(&:first)).to eq(found.map(&:first).sort)
    expect(found.map { |_, start, _| text_of(start) }.join).not_to match(/lydia|netherfield/)
  end

  it "finds nothing in another text or in music" do
    match = described_class.new(sentences)
    expect(match.call(heard("Call me Ishmael. Some years ago, never mind how long precisely, having little or no money in my purse, I thought I would sail about a little."))).to eq([])
    expect(match.call([])).to eq([])
    expect(match.call([ { "start" => 0, "end" => 30, "text" => "" }, { "start" => nil, "end" => nil, "text" => nil } ])).to eq([])
  end
end
