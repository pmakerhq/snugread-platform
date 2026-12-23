# Streams the signed-in user's reading sessions as a CSV download.
module ReadingCsvSending
  private
    def send_reading_csv
      response.headers["Content-Disposition"] = ActionDispatch::Http::ContentDisposition.format(
        disposition: "attachment", filename: "snugread-reading-#{Time.zone.today.iso8601}.csv")
      response.headers["Content-Type"] = "text/csv; charset=utf-8"
      response.headers["Last-Modified"] = Time.current.httpdate
      self.response_body = ReadingSessions::CsvExport.new(Current.user).each
    end
end
