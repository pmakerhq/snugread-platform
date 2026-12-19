// Entry point of the PDF reader. Loaded only on the PDF reader page. pdf_viewer.mjs reads
// `globalThis.pdfjsLib`, so the global must be set before it is evaluated (hence the side-effect import).
import "./reader/pdfjs_global"
import { Application } from "@hotwired/stimulus"
import Dialog from "@stimulus-components/dialog"
import ReaderPdfController from "./reader/reader_pdf_controller"
import ReaderTocController from "./reader/reader_toc_controller"
import "pdfjs-dist/web/pdf_viewer.css"

const application = Application.start()
application.register("dialog", Dialog)
application.register("reader-pdf", ReaderPdfController)
application.register("reader-toc", ReaderTocController)
