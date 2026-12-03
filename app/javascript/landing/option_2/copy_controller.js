import { Controller } from '@hotwired/stimulus'

// "Copy email" next to the mailto link. Hidden without JavaScript (the mailto link always works). On success
// the label flips to "Copied" for a moment and a polite live region announces it; if the clipboard is not
// available, the live region reads the address out instead.
export default class extends Controller {
  static targets = ['button', 'label', 'icon', 'status']
  static values = { text: String }

  connect () {
    this.buttonTarget.hidden = false
  }

  disconnect () {
    clearTimeout(this.timer)
  }

  async copy () {
    let copied = false
    try {
      await navigator.clipboard.writeText(this.textValue)
      copied = true
    } catch (error) {
      copied = this.fallbackCopy()
    }
    clearTimeout(this.timer)
    if (copied) {
      this.labelTarget.textContent = 'Copied'
      this.iconTarget.className = 'bi bi-check2'
      this.announce('Email address copied')
      this.timer = setTimeout(() => this.restore(), 2500)
    } else {
      this.announce(`Copying didn’t work. The address is ${this.textValue}`)
    }
  }

  fallbackCopy () {
    const field = document.createElement('textarea')
    field.value = this.textValue
    field.setAttribute('readonly', '')
    field.className = 'sr-only'
    document.body.append(field)
    field.select()
    let copied = false
    try {
      copied = document.execCommand('copy')
    } catch (error) {
      copied = false
    }
    field.remove()
    this.buttonTarget.focus()
    return copied
  }

  // Clear first so repeating the same message is announced again.
  announce (message) {
    this.statusTarget.textContent = ''
    window.setTimeout(() => { this.statusTarget.textContent = message }, 60)
  }

  restore () {
    this.labelTarget.textContent = 'Copy email'
    this.iconTarget.className = 'bi bi-copy'
  }
}
