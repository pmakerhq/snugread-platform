# Receives book files in chunks (tus protocol), so uploads pass proxies that cap the request body
# (100 MB on Cloudflare) and resume after a network cut. Mounted for signed-in users only. The
# finished file waits in the disposable cache until UploadsController hands it to BookUpload.
class ResumableUpload < Tus::Server
  CHUNK_SIZE = 50.megabytes
  EXPIRATION = 1.day

  opts[:expiration_time] = EXPIRATION

  class << self
    def root = Rails.root.join("storage/cache/uploads")
    def storage = Tus::Storage::Filesystem.new(root)
    def expire! = storage.expire_files(EXPIRATION.ago)

    # Yields the finished file, then deletes it. Nil when the id is unknown or the file incomplete.
    def take(uid, filename:)
      return unless uid.to_s.match?(/\A\h{32}\z/)

      info = Tus::Info.new(storage.read_info(uid))
      return unless info.offset == info.length

      begin
        root.join(uid).open("rb") { |file| yield ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: filename.to_s) }
      ensure
        storage.delete_file(uid)
      end
    rescue Tus::NotFound
      nil
    end
  end

  def storage = self.class.storage
  def max_size = BookUpload.max_size
end
