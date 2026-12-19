// Entry point of the comic reader (CBZ, CBR). Loaded only on the comic reader page.
import { Application } from "@hotwired/stimulus"
import ReaderComicController from "./reader/reader_comic_controller"

const application = Application.start()
application.register("reader-comic", ReaderComicController)
