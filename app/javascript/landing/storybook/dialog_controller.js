import { Controller } from '@hotwired/stimulus'

// The "Get started" dialog: what to email Ruby for Good to set up a program, with the address, an
// email app link and copy buttons. Every opener is a link to #contact, so without JavaScript (or
// without <dialog>) the page still scrolls to the contact section. Copy buttons ship hidden and
// are revealed only where the Clipboard API exists. Results are announced via a role="status"
// region and the button label reads "Copied" for two seconds.
export default class extends Controller {
  static targets = ['dialog', 'copy', 'status']

  connect () {
    if (navigator.clipboard && window.isSecureContext) {
      this.copyTargets.forEach((button) => { button.hidden = false })
    }
  }

  disconnect () {
    clearTimeout(this.timer)
  }

  open (event) {
    if (typeof this.dialogTarget.showModal !== 'function') return
    event.preventDefault()
    this.opener = event.currentTarget
    this.dialogTarget.showModal()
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
