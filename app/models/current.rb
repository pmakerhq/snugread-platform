class Current < ActiveSupport::CurrentAttributes
  attribute :session, :api_token

  def user
    api_token&.user || session&.user
  end
end
