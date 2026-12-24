require "rails_helper"

RSpec.describe ReadingTogetherChannel do
  let(:user) { create(:user) }

  def stream_of(someone) = Turbo::StreamsChannel.signed_stream_name([ someone, ReadingTogether::STREAM ])

  before { stub_connection current_user: user }

  it "streams to the user it was signed for" do
    subscribe signed_stream_name: stream_of(user)
    expect(subscription).to be_confirmed
    expect(subscription.streams.size).to eq(1)
  end

  it "refuses the stream of someone else, another stream and an unsigned name" do
    [ stream_of(create(:user)), Turbo::StreamsChannel.signed_stream_name("books"), "books", nil ].each do |signed_stream_name|
      subscribe(signed_stream_name:)
      expect(subscription).to be_rejected
    end
  end
end
