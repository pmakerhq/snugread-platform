# The stream of one user: a signed name copied from their page is refused to anyone else.
class ReadingTogetherChannel < Turbo::StreamsChannel
  def subscribed
    own = self.class.send(:stream_name_from, [ current_user, ReadingTogether::STREAM ])
    verified_stream_name_from_params == own ? super : reject
  end
end
