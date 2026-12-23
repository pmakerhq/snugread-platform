# Requests sent by app/javascript/offline: what was made offline can be sent long after, when someone else is signed in
# on the same browser. The request says whose it is, and is refused for anyone else (the device then keeps it).
module OfflineWrites
  extend ActiveSupport::Concern
  include ClientTimes

  included do
    before_action { head :unauthorized if ![ nil, Current.user.id.to_s ].include?(request.headers["X-SnugRead-User"]) }
  end
end
