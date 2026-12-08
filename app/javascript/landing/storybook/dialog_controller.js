import { Controller } from '@hotwired/stimulus'

// Each landing dialog has its own scope. Contact links fall back to #contact, while modal-only
// buttons ship hidden until the browser can open a native dialog.
export default class extends Controller {
  static targets = ['dialog', 'trigger', 'scrollRegion', 'copy', 'status']

  connect () {
    if (this.supportsModal) this.triggerTargets.forEach((button) => { button.hidden = false })
    if (navigator.clipboard && window.isSecureContext) {
      this.copyTargets.forEach((button) => { button.hidden = false })
    }
  }

  disconnect () {
    clearTimeout(this.timer)
  }

  open (event) {
    if (!this.supportsModal) return
    event.preventDefault()
    this.opener = event.currentTarget
    this.dialogTarget.showModal()
    if (this.hasScrollRegionTarget) this.scrollRegionTarget.scrollTop = 0
  }

  close () {
    this.dialogTarget.close()
  }

  // A click on the backdrop lands on the <dialog> element itself, not on its panel.
  backdrop (event) {
    if (event.target === this.dialogTarget) this.close()
  }

  closed () {
    if (this.opener) this.opener.focus()
  }

  get supportsModal () {
    return typeof this.dialogTarget.showModal === 'function'
  }

  async copy (event) {
    const button = event.currentTarget
    const label = button.querySelector('[data-label]')
    const { text, what } = event.params
    try {
      await navigator.clipboard.writeText(text)
      this.flash(button, label, 'Copied', `${what} copied to the clipboard`)
    } catch {
      this.flash(button, label, 'Copy failed', `Could not copy the ${what}`)
    }
  }

  flash (button, label, message, announcement) {
    if (!label.dataset.original) label.dataset.original = label.textContent
    label.textContent = message
    button.dataset.state = message === 'Copied' ? 'copied' : 'failed'
    this.statusTarget.textContent = announcement
    clearTimeout(this.timer)
    this.timer = setTimeout(() => {
      label.textContent = label.dataset.original
      delete button.dataset.state
      this.statusTarget.textContent = ''
    }, 2000)
  }
}
