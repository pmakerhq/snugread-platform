// Entry point of the reflowable reader (EPUB, MOBI, AZW3). Loaded only on the reader page.
import { Application } from "@hotwired/stimulus"
import Dialog from "@stimulus-components/dialog"
import ReaderController from "./reader/reader_controller"
import ReaderTocController from "./reader/reader_toc_controller"

const application = Application.start()
application.register("dialog", Dialog)
application.register("reader", ReaderController)
application.register("reader-toc", ReaderTocController)
