json.partial! "books/audiobooks/audiobook", audiobook: @audiobook, track_url: ->(number) { api_v1_book_audiobook_track_url(@book, number, v: @audiobook.fingerprint.first(12)) }
