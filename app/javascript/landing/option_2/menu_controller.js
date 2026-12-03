import { Controller } from '@hotwired/stimulus'

// The header's section menu below lg is a native <details>, so it opens and closes without JavaScript.
// This adds what <details> lacks: close after a link is picked, on Escape (focus returns to the summary)
// and on a click outside.
export default class extends Controller {
  static targets = ['summary']

  connect () {
    this.onOutside = event => {
      if (this.element.open && !this.element.contains(event.target)) this.element.open = false
    }
    document.addEventListener('click', this.onOutside)
  }

  disconnect () {
    document.removeEventListener('click', this.onOutside)
  }

  close () {
    this.element.open = false
  }

  escape () {
    if (!this.element.open) return
    this.element.open = false
    this.summaryTarget.focus()
  }
}
