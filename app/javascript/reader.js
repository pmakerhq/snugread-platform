// Entry point of the reflowable reader (EPUB, MOBI, AZW3). Loaded only on the reader page.
import { Application } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import Dialog from "@stimulus-components/dialog"
import Notification from "@stimulus-components/notification"
import "./reader/turbo_frames"
import AutofocusController from "./controllers/autofocus_controller"
import OfflineReadingController from "./reader/offline_reading_controller"
import { prepare } from "./offline/reader"
import ReaderBookmarkController from "./reader/reader_bookmark_controller"
import ReadingProgressController from "./reader/reading_progress_controller"
import ReaderAnnotationsController from "./reader/reader_annotations_controller"
import ReaderCopyController from "./reader/reader_copy_controller"
import ReaderController from "./reader/reader_controller"
import ReaderCharacterController from "./reader/reader_character_controller"
import ReaderRecallController from "./reader/reader_recall_controller"
import ReaderFootnotesController from "./reader/reader_footnotes_controller"
import ReaderLookupController from "./reader/reader_lookup_controller"
import ReaderQuoteController from "./reader/reader_quote_controller"
import ReaderReturnController from "./reader/reader_return_controller"
import ReaderSearchController from "./reader/reader_search_controller"
import ReaderSettingsController from "./reader/reader_settings_controller"
import ReaderTocController from "./reader/reader_toc_controller"
import ReaderNoteShareController from "./reader/reader_note_share_controller"
import ReaderToolsController from "./reader/reader_tools_controller"
import ReaderTogetherController from "./reader/reader_together_controller"
import ReaderListenController from "./reader/reader_listen_controller"
import ReaderAudiobookController from "./reader/reader_audiobook_controller"
import ReaderPaceController from "./reader/reader_pace_controller"
import ReaderSleepController from "./reader/reader_sleep_controller"

// Turbo Frames load the highlights panel; the reader page itself is never navigated by Turbo.
Turbo.session.drive = false

await prepare()

const application = Application.start()
application.register("offline-reading", OfflineReadingController)
application.register("dialog", Dialog)
application.register("bookmarks-dialog", Dialog)
application.register("autofocus", AutofocusController)
application.register("reader-bookmark", ReaderBookmarkController)
application.register("notification", Notification)
application.register("reader", ReaderController)
application.register("reader-annotations", ReaderAnnotationsController)
application.register("reading-progress", ReadingProgressController)
application.register("reader-toc", ReaderTocController)
application.register("reader-settings", ReaderSettingsController)
application.register("reader-tools", ReaderToolsController)
application.register("reader-recall", ReaderRecallController)
application.register("reader-character", ReaderCharacterController)
application.register("reader-together", ReaderTogetherController)
application.register("reader-copy", ReaderCopyController)
application.register("reader-search", ReaderSearchController)
application.register("reader-return", ReaderReturnController)
application.register("reader-footnotes", ReaderFootnotesController)
application.register("reader-quote", ReaderQuoteController)
application.register("reader-lookup", ReaderLookupController)
application.register("reader-note-share", ReaderNoteShareController)
application.register("reader-listen", ReaderListenController)
application.register("reader-audiobook", ReaderAudiobookController)
application.register("reader-pace", ReaderPaceController)
application.register("reader-sleep", ReaderSleepController)
