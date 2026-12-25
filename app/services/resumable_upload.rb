# Receives book files in chunks (tus protocol), so uploads pass proxies that cap the request body
# (100 MB on Cloudflare) and resume after a network cut. For signed-in users: the web session or an
# API token. The finished file waits in the disposable cache until an uploads controller (web or
# API) hands it to BookUpload.
class ResumableUpload < Tus::Server
  CHUNK_SIZE = 50.megabytes
  EXPIRATION = 1.day
  # An upload that received nothing for this long no longer holds the background work (UploadPause).
  IDLE = 1.minute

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

    # Yields the finished file, then deletes it. Nil when the id is unknown or the file incomplete.
    def take(uid, filename:)
      return unless uid.to_s.match?(/\A\h{32}\z/)

      info = Tus::Info.new(storage.read_info(uid))
      return unless info.offset == info.length

      begin
        root.join(uid).open("rb") { |file| yield ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: filename.to_s) }
      ensure
        storage.delete_file(uid)
        UploadPause.release
      end
    rescue Tus::NotFound
      nil
    end

    private
      def authenticated?(request)
        token, = ActionController::HttpAuthentication::Token.token_and_options(request)
        return ApiToken.authenticate(token).present? if token

        id = request.cookie_jar.signed[:session_id]
        id.present? && Session.find_by(id: id)&.user&.disabled? == false
      end
  end

  def storage = self.class.storage
  def max_size = BookUpload.max_size

  # A relative Location: the public scheme and host are not always known behind a proxy.
  def created!(location) = super(URI(location).path)
end
