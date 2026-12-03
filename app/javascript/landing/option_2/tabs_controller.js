import { Controller } from '@hotwired/stimulus'

// ARIA tabs (APG "tabs with automatic activation") for the role panels. The server renders plain stacked
// panels and a hidden tablist, so without JavaScript every panel is readable. Connecting turns the panels
// into tabpanels, shows the tablist and keeps one tab in the tab order (roving tabindex).
export default class extends Controller {
  static targets = ['list', 'tab', 'panel']

  connect () {
    this.tabTargets.forEach((tab, index) => {
      const panel = this.panelTargets[index]
      panel.setAttribute('role', 'tabpanel')
      panel.setAttribute('aria-labelledby', tab.id)
      panel.tabIndex = 0
    })
    this.listTarget.hidden = false
    this.element.classList.add('is-tabbed')
    const selected = this.tabTargets.findIndex(tab => tab.getAttribute('aria-selected') === 'true')
    this.show(Math.max(selected, 0), false)
  }

  select (event) {
    this.show(this.tabTargets.indexOf(event.currentTarget), true)
  }

  key (event) {
    const count = this.tabTargets.length
    const index = this.tabTargets.indexOf(event.currentTarget)
    const next = {
      ArrowRight: (index + 1) % count,
      ArrowLeft: (index - 1 + count) % count,
      Home: 0,
      End: count - 1
    }[event.key]
    if (next === undefined) return
    event.preventDefault()
    this.show(next, true)
  }

  show (index, focus) {
    this.tabTargets.forEach((tab, position) => {
      const selected = position === index
      tab.setAttribute('aria-selected', String(selected))
      tab.tabIndex = selected ? 0 : -1
      this.panelTargets[position].hidden = !selected
    })
    this.listTarget.style.setProperty('--lp2-tab', index)
    if (focus) this.tabTargets[index].focus()
  }
}
