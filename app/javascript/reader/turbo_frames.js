// The reader pages only use Turbo Frames and Streams (bookmarks panel), never Drive: every other link
// leaves the reader with a full page load.
import { Turbo } from "@hotwired/turbo-rails"

Turbo.session.drive = false
