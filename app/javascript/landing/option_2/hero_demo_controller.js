import { Controller } from '@hotwired/stimulus'

// Plays the hero's "Log a contact" mock. The markup is the mock's final state, so it reads fully without
// JavaScript or with reduced motion. Arming adds .is-armed to the demo, and each step toggles .is-on on the
// items whose [data-lp2-on] / [data-lp2-off] range covers it (CSS crossfades opacity and transform only).
// It autoplays and loops only without a reduced-motion preference, pauses itself while off screen or in a
// hidden tab, and the visible toggle (WCAG 2.2.2) pauses and resumes it.
const DELAYS = [0, 900, 420, 420, 650, 650, 750, 1000, 1200, 900, 700, 500] // ms to reach step i from i - 1
const HOLD = 5200 // time on the finished state before the loop starts over
const RESTART = 900 // time on the empty form before the first step

export default class extends Controller {
  static targets = ['demo', 'toggle', 'label', 'icon']

  connect () {
    this.items = [...this.demoTarget.querySelectorAll('[data-lp2-on], [data-lp2-off]')]
    this.last = DELAYS.length - 1
    this.step = this.last
    this.playing = false
    this.visible = false
    this.userPaused = window.matchMedia('(prefers-reduced-motion: reduce)').matches
    this.toggleTarget.hidden = false
    this.updateToggle()

    this.onVisibility = () => this.sync()
    document.addEventListener('visibilitychange', this.onVisibility)
    if ('IntersectionObserver' in window) {
      this.observer = new IntersectionObserver(entries => {
        this.visible = entries[entries.length - 1].isIntersecting
        this.sync()
      }, { threshold: 0.2 })
      this.observer.observe(this.demoTarget)
    } else {
      this.visible = true
      this.sync()
    }
  }

  disconnect () {
    clearTimeout(this.timer)
    this.observer?.disconnect()
    document.removeEventListener('visibilitychange', this.onVisibility)
  }

  toggle () {
    this.userPaused = !this.userPaused
    this.sync()
  }

  sync () {
    const shouldPlay = !this.userPaused && this.visible && !document.hidden
    if (shouldPlay && !this.playing) this.play()
    if (!shouldPlay && this.playing) this.pause()
    this.updateToggle()
  }

  play () {
    this.playing = true
    this.demoTarget.classList.remove('is-paused')
    if (this.demoTarget.classList.contains('is-armed')) {
      this.schedule(this.nextDelay())
    } else {
      this.demoTarget.classList.add('is-armed')
      this.restart()
    }
  }

  pause () {
    this.playing = false
    clearTimeout(this.timer)
    this.demoTarget.classList.add('is-paused')
  }

  restart () {
    this.step = 0
    this.render()
    this.schedule(RESTART)
  }

  advance () {
    if (this.step >= this.last) return this.restart()
    this.step += 1
    this.render()
    this.schedule(this.nextDelay())
  }

  nextDelay () {
    return this.step >= this.last ? HOLD : DELAYS[this.step + 1]
  }

  schedule (ms) {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.advance(), ms)
  }

  render () {
    for (const item of this.items) {
      const on = item.dataset.lp2On === undefined ? -Infinity : Number(item.dataset.lp2On)
      const off = item.dataset.lp2Off === undefined ? Infinity : Number(item.dataset.lp2Off)
      item.classList.toggle('is-on', this.step >= on && this.step < off)
    }
  }

  updateToggle () {
    this.labelTarget.textContent = this.userPaused ? 'Play demo' : 'Pause demo'
    this.iconTarget.className = this.userPaused ? 'bi bi-play-fill' : 'bi bi-pause-fill'
  }
}
