import { Controller } from "@hotwired/stimulus"
import { canKeep, userId } from "../offline/page"
import { cancelBook, keepBook, percentDone, removeBook, watchCopies } from "../offline/keeping"

// "Keep on this device" on the book page and in the menu of a card (Sr::KeepOfflineComponent): shows the part that
// matches what this browser holds, and stays hidden where a browser cannot keep anything.
export default class extends Controller {
  static targets = [ "keep", "downloading", "kept", "percent", "bar", "notice", "noticeText" ]
  static values = { book: Object, errors: Object, waiting: String }

  connect() {
    if (!userId() || !canKeep()) return
    this.stopWatching = watchCopies(copies => this.show(copies.find(({ book }) => book === this.bookValue.id)))
  }

  disconnect() {
    this.stopWatching?.()
  }

  keep() { keepBook(this.bookValue) }
  cancel() { cancelBook(this.bookValue.id) }
  remove() { removeBook(this.bookValue.id) }

  show(record) {
    const hadFocus = this.element.contains(document.activeElement)
    const job = record?.job
    const downloading = Boolean(job && !job.error)
    this.element.hidden = false
    this.toggle(this.keepTargets, !downloading && !record?.copy)
    this.toggle(this.downloadingTargets, downloading)
    this.toggle(this.keptTargets, !downloading && Boolean(record?.copy))

    if (downloading) {
      const percent = percentDone(job)
      this.percentTarget.textContent = new Intl.NumberFormat(document.documentElement.lang, { style: "percent" }).format(percent / 100)
      if (this.hasBarTarget) {
        this.barTarget.setAttribute("aria-valuenow", percent)
        this.barTarget.querySelector(".sr-progress__fill").style.width = `${percent}%`
      }
    }
    if (this.hasNoticeTarget) {
      const notice = job?.error ? this.errorsValue[job.error] : downloading && job.waiting ? this.waitingValue : ""
      this.noticeTarget.hidden = !notice
      this.noticeTextTarget.textContent = notice
    }
    // The button that was pressed is gone: the one that took its place gets the focus.
    const { activeElement } = document
    if (hadFocus && !(this.element.contains(activeElement) && activeElement.checkVisibility())) this.visibleButton?.focus()
  }

  get visibleButton() {
    return [ ...this.element.querySelectorAll("button") ].find(button => button.checkVisibility())
  }

  toggle(targets, visible) {
    targets.forEach(target => { target.hidden = !visible })
  }
}
