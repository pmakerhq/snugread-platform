// Entry point of the comic reader (CBZ, CBR). Loaded only on the comic reader page.
import { Application } from "@hotwired/stimulus"
import Dialog from "@stimulus-components/dialog"
import Notification from "@stimulus-components/notification"
import "./reader/turbo_frames"
import AutofocusController from "./controllers/autofocus_controller"
import OfflineReadingController from "./reader/offline_reading_controller"
import { prepare } from "./offline/reader"
import ReaderBookmarkController from "./reader/reader_bookmark_controller"
import ReadingProgressController from "./reader/reading_progress_controller"
import ReaderComicController from "./reader/reader_comic_controller"
import ReaderSettingsController from "./reader/reader_settings_controller"
import ReaderToolsController from "./reader/reader_tools_controller"
import ReaderTogetherController from "./reader/reader_together_controller"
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
application.register("reader-comic", ReaderComicController)
application.register("reader-settings", ReaderSettingsController)
application.register("reader-tools", ReaderToolsController)
application.register("reader-together", ReaderTogetherController)
application.register("reader-sleep", ReaderSleepController)
