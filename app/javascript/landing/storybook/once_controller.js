import { Controller } from '@hotwired/stimulus'

// The story's trail, stickers, lamp and check marks are drawn by CSS scroll-driven animations, which
// run backwards when the reader scrolls up. Once an item has scrolled well past (its bottom is above
// 40% of the viewport, after every animation on it has finished), this marks it lp3-done so the CSS
// freezes it in its finished state. Without JS, or without scroll-driven animation support, the
// items are simply shown finished from the start.
export default class extends Controller {
  static targets = ['item']

  connect () {
    this.pending = new Set(this.itemTargets)
    this.onScroll = () => {
      if (this.frame) return
      this.frame = window.requestAnimationFrame(() => {
        this.frame = null
        this.check()
      })
    }
    window.addEventListener('scroll', this.onScroll, { passive: true })
    window.addEventListener('resize', this.onScroll, { passive: true })
    this.check()
  }

  disconnect () {
    window.removeEventListener('scroll', this.onScroll)
    window.removeEventListener('resize', this.onScroll)
    if (this.frame) window.cancelAnimationFrame(this.frame)
    this.frame = null
  }

  check () {
    const line = window.innerHeight * 0.4
    for (const item of this.pending) {
      if (item.getBoundingClientRect().bottom < line) {
        item.classList.add('lp3-done')
        this.pending.delete(item)
      }
    }
    if (this.pending.size === 0) this.disconnect()
  }
}
