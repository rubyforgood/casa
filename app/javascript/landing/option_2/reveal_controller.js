import { Controller } from '@hotwired/stimulus'

// Fades [data-lp2-reveal] blocks up as they enter the viewport, once. The hidden starting state only
// exists after this controller adds .lp2-reveal-on, and only without a reduced-motion preference (see
// option_2.css), so with JavaScript off or reduced motion on every block is simply visible.
export default class extends Controller {
  connect () {
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches || !('IntersectionObserver' in window)) return

    this.observer = new IntersectionObserver(entries => {
      for (const entry of entries) {
        if (!entry.isIntersecting) continue
        entry.target.classList.add('is-in')
        this.observer.unobserve(entry.target)
      }
    }, { rootMargin: '0px 0px -6% 0px', threshold: 0.06 })
    this.element.querySelectorAll('[data-lp2-reveal]').forEach(item => this.observer.observe(item))
    this.element.classList.add('lp2-reveal-on')
  }

  disconnect () {
    this.observer?.disconnect()
  }
}
