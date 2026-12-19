# Rails' send_file ignores Range; Rack::Files implements it (206, Accept-Ranges). A whole file keeps its
# to_path body, so Rack::Sendfile (Thruster in production) can still serve the bytes.
module RangeFileSending
  private
    def send_range_file(path, type:, disposition:, filename: nil)
      status, headers, body = Rack::Files.new(File.dirname(path)).call(request.env.merge("PATH_INFO" => "/#{Rack::Utils.escape_path(File.basename(path))}"))
      headers.each { |name, value| response.headers[name] = value }
      response.headers["Accept-Ranges"] = "bytes"
      response.headers["Content-Type"] = type
      response.headers["Content-Disposition"] = ActionDispatch::Http::ContentDisposition.format(disposition: disposition, filename: filename)
      self.status = status
      self.response_body = body
    end
end
