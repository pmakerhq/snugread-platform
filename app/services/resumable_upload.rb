# Receives book files in chunks (tus protocol), so uploads pass proxies that cap the request body
# (100 MB on Cloudflare) and resume after a network cut. For signed-in users: the web session or an
# API token. The finished file waits in the disposable cache until an uploads controller (web or
# API) hands it to BookUpload.
class ResumableUpload < Tus::Server
  # Small, so a slow disk or network finishes each request long before a proxy gives up on it, and a cut
  # loses little.
  CHUNK_SIZE = 8.megabytes
  EXPIRATION = 1.day
  # An upload that received nothing for this long no longer holds the background work (UploadPause).
  IDLE = 1.minute

  # Another request is adding the same file to its library: ask again later.
  Busy = Class.new(StandardError)

  opts[:expiration_time] = EXPIRATION

  class << self
    def call(env)
      if authenticated?(ActionDispatch::Request.new(env))
        return super.tap { |status, *| UploadPause.hold if status.in?([ 201, 204 ]) && env["REQUEST_METHOD"].in?(%w[ POST PATCH ]) }
      end

      [ 401, { "content-type" => "text/plain", "www-authenticate" => 'Bearer realm="SnugRead"' }, [ "Unauthorized" ] ]
    end

    def root = Rails.root.join("storage/cache/uploads")
    def storage = Tus::Storage::Filesystem.new(root)
    def expire! = storage.expire_files(EXPIRATION.ago)

    # Whether a file is arriving, or waits to be added to its library.
    def active?
      root.glob("*").any? do |path|
        path.mtime > IDLE.ago
      rescue Errno::ENOENT
        false
      end
    end

    # Yields the finished file, deletes it, and returns the BookUpload::Result of the block. Nil when the id
    # is unknown or the file incomplete. Safe to ask again when the answer got lost: a file already added
    # gives the same result, one being added raises Busy, and one whose addition failed is still there.
    def take(uid, filename:)
      return unless uid.to_s.match?(/\A\h{32}\z/)

      info = Tus::Info.new(storage.read_info(uid))
      return unless info.offset == info.length

      root.join(uid).open("r+b") do |file|
        raise Busy unless file.flock(File::LOCK_EX | File::LOCK_NB)
        return answered(uid) unless root.join(uid).exist? # added by another request just before the lock

        result = yield ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: filename.to_s)
        Rails.cache.write("resumable_upload/#{uid}", [ result.status, result.message, result.book&.id ], expires_in: EXPIRATION)
        storage.delete_file(uid)
        result
      end.tap { UploadPause.release }
    rescue Tus::NotFound, Errno::ENOENT
      answered(uid)
    end

    private
      def answered(uid)
        status, message, book_id = Rails.cache.read("resumable_upload/#{uid}")
        BookUpload::Result.new(status, message, Book.find_by(id: book_id)) if status
      end

      def authenticated?(request)
        token, = ActionController::HttpAuthentication::Token.token_and_options(request)
        return allowed?(ApiToken.authenticate(token)&.user) if token

        id = request.cookie_jar.signed[:session_id]
        id.present? && allowed?(Session.find_by(id: id)&.user)
      end

      def allowed?(user) = user.present? && user.active? && user.can_upload?
  end

  def storage = self.class.storage
  def max_size = BookUpload.max_size

  # A relative Location: the public scheme and host are not always known behind a proxy.
  def created!(location) = super(URI(location).path)
end
