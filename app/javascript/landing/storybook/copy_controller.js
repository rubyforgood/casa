import { Controller } from '@hotwired/stimulus'
import { canCopy, copyText } from './clipboard'

// "Copy email" next to the mailto link. The button ships hidden and is only revealed when the
// browser can copy (the Clipboard API, or the legacy fallback over plain http), so it never appears
// as a control that does nothing. The result is announced through a role="status" live region and
// the label changes to "Copied" for a few seconds.
export default class extends Controller {
  static targets = ['button', 'label', 'icon', 'status']

  connect () {
    if (this.hasButtonTarget && canCopy()) {
      this.buttonTarget.hidden = false
    }
  }

  disconnect () {
    clearTimeout(this.timer)
  }

  async copy (event) {
    const text = event.params.text
    try {
      await copyText(text)
      this.show('Copied', 'bi-check2', `Copied ${text} to the clipboard`)
    } catch {
      this.show('Copy failed', 'bi-exclamation-circle', 'Could not copy the email address. It is ' + text)
    }
  }

  show (label, icon, message) {
    this.labelTarget.textContent = label
    this.iconTarget.className = `bi ${icon}`
    this.statusTarget.textContent = message
    clearTimeout(this.timer)
    this.timer = setTimeout(() => {
      this.labelTarget.textContent = 'Copy email'
      this.iconTarget.className = 'bi bi-copy'
      this.statusTarget.textContent = ''
    }, 3000)
  }
}
