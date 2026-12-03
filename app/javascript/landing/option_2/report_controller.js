import { Controller } from '@hotwired/stimulus'

// "Generate report" demo. The server renders the filled draft (the no-JavaScript view). Connecting arms the
// demo: the draft shows skeleton lines and the button appears. Generating flies a copy of each contact's
// date chip into the document (Web Animations, transform and opacity only), then the CSS fills the draft
// section by section. A role="status" region announces progress. Reduced motion skips the flight and the
// fill transitions, so the draft swaps in at once with the same announcement.
const FLIGHT_MS = 900
const STAGGER_MS = 130
const FILL_MS = 1900

export default class extends Controller {
  static targets = ['card', 'button', 'generateLabel', 'resetLabel', 'status', 'doc', 'page']
  static values = { filledLabel: String, emptyLabel: String }

  connect () {
    this.filled = false
    this.busy = false
    this.element.classList.add('is-armed')
    this.docTarget.setAttribute('aria-label', this.emptyLabelValue)
    this.buttonTarget.hidden = false
  }

  disconnect () {
    clearTimeout(this.timer)
    this.element.querySelectorAll('.lp2-packet').forEach(packet => packet.remove())
  }

  toggle () {
    if (this.busy) return
    if (this.filled) {
      this.reset()
    } else {
      this.generate()
    }
  }

  generate () {
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches
    this.busy = true
    this.buttonTarget.setAttribute('aria-disabled', 'true')
    this.setStatus('Generating draft…', 'busy')
    const flight = reduced ? 0 : this.fly()
    this.timer = setTimeout(() => {
      this.element.classList.add('is-filled')
      this.timer = setTimeout(() => this.finish(), reduced ? 0 : FILL_MS)
    }, flight)
  }

  finish () {
    this.filled = true
    this.busy = false
    this.buttonTarget.removeAttribute('aria-disabled')
    this.docTarget.setAttribute('aria-label', this.filledLabelValue)
    this.showLabel(this.resetLabelTarget)
    this.setStatus('Draft ready to finish in Word', 'done')
  }

  reset () {
    this.filled = false
    this.element.classList.remove('is-filled')
    this.docTarget.setAttribute('aria-label', this.emptyLabelValue)
    this.showLabel(this.generateLabelTarget)
    this.setStatus('Draft cleared')
  }

  // Both labels stay in the button (one grid cell, so its width never changes); only one is shown and named.
  showLabel (label) {
    for (const each of [this.generateLabelTarget, this.resetLabelTarget]) {
      const idle = each !== label
      each.classList.toggle('invisible', idle)
      if (idle) {
        each.setAttribute('aria-hidden', 'true')
      } else {
        each.removeAttribute('aria-hidden')
      }
    }
  }

  setStatus (text, state = null) {
    const status = this.statusTarget
    status.textContent = ''
    if (state) {
      const icon = document.createElement(state === 'done' ? 'i' : 'span')
      icon.className = state === 'done' ? 'bi bi-check-circle-fill' : 'lp2-spinner'
      icon.setAttribute('aria-hidden', 'true')
      status.append(icon)
    }
    status.append(text)
    status.classList.toggle('is-done', state === 'done')
    status.classList.toggle('is-busy', state === 'busy')
  }

  // Sends a copy of each card's date chip to the document's "persons interviewed" rows. Returns the time
  // (ms) at which the draft should start filling.
  fly () {
    const root = this.element.getBoundingClientRect()
    const rows = this.pageTarget.querySelectorAll('.lp2-doc-table .lp2-fill')
    this.cardTargets.forEach((card, index) => {
      const source = card.querySelector('[data-lp2-packet]') || card
      const from = source.getBoundingClientRect()
      const to = (rows[index] || this.pageTarget).getBoundingClientRect()
      const packet = source.cloneNode(true)
      packet.removeAttribute('data-lp2-packet')
      packet.classList.add('lp2-packet')
      packet.setAttribute('aria-hidden', 'true')
      this.element.append(packet)

      const x0 = from.left - root.left
      const y0 = from.top - root.top
      const x1 = to.left - root.left + to.width * 0.42
      const y1 = to.top - root.top + (to.height - from.height) / 2
      const animation = packet.animate([
        { transform: `translate(${x0}px, ${y0}px) scale(1)`, opacity: 0 },
        { transform: `translate(${x0}px, ${y0 - 6}px) scale(1.08)`, opacity: 1, offset: 0.15 },
        { transform: `translate(${x1}px, ${y1}px) scale(0.92)`, opacity: 1, offset: 0.85 },
        { transform: `translate(${x1}px, ${y1}px) scale(0.7)`, opacity: 0 }
      ], { duration: FLIGHT_MS, delay: index * STAGGER_MS, easing: 'cubic-bezier(0.45, 0, 0.2, 1)', fill: 'both' })
      animation.finished.then(() => packet.remove(), () => packet.remove())
    })
    return FLIGHT_MS + (this.cardTargets.length - 1) * STAGGER_MS - 300
  }
}
