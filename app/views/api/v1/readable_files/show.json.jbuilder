json.book_id @book.id
json.(@readable_file, :status, :format, :source_checksum, :checksum, :file_size)
json.download_url @readable_file.ready? ? download_api_v1_book_readable_file_url(@book) : nil
json.error @readable_file.failed? ? { code: @readable_file.error_code, message: @readable_file.error_message } : nil
