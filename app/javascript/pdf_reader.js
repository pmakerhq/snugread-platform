// Entry point of the PDF reader. Loaded only on the PDF reader page. pdf_viewer.mjs reads
// `globalThis.pdfjsLib`, so the global must be set before it is evaluated (hence the side-effect import).
import "./reader/pdfjs_global"
import { Application } from "@hotwired/stimulus"
import Dialog from "@stimulus-components/dialog"
import Notification from "@stimulus-components/notification"
import "./reader/turbo_frames"
import AutofocusController from "./controllers/autofocus_controller"
import OfflineReadingController from "./reader/offline_reading_controller"
import { prepare } from "./offline/reader"
import ReaderBookmarkController from "./reader/reader_bookmark_controller"
import ReadingProgressController from "./reader/reading_progress_controller"
import ReaderPdfController from "./reader/reader_pdf_controller"
import ReaderRecallController from "./reader/reader_recall_controller"
import ReaderReturnController from "./reader/reader_return_controller"
import ReaderSearchController from "./reader/reader_search_controller"
import ReaderSettingsController from "./reader/reader_settings_controller"
import ReaderTocController from "./reader/reader_toc_controller"
import ReaderToolsController from "./reader/reader_tools_controller"
import ReaderTogetherController from "./reader/reader_together_controller"
import "pdfjs-dist/web/pdf_viewer.css"
import ReaderSleepController from "./reader/reader_sleep_controller"

await prepare()

const application = Application.start()
application.register("offline-reading", OfflineReadingController)
application.register("dialog", Dialog)
application.register("bookmarks-dialog", Dialog)
application.register("autofocus", AutofocusController)
application.register("reader-bookmark", ReaderBookmarkController)
application.register("notification", Notification)
application.register("reading-progress", ReadingProgressController)
application.register("reader-pdf", ReaderPdfController)
application.register("reader-toc", ReaderTocController)
application.register("reader-settings", ReaderSettingsController)
application.register("reader-tools", ReaderToolsController)
application.register("reader-recall", ReaderRecallController)
application.register("reader-search", ReaderSearchController)
application.register("reader-return", ReaderReturnController)
application.register("reader-together", ReaderTogetherController)
application.register("reader-sleep", ReaderSleepController)
