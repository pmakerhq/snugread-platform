json.partial! "books/audiobooks/audiobook", audiobook: @audiobook, track_url: ->(number) { book_audiobook_track_path(@book, number, v: @audiobook.fingerprint.first(12)) }
