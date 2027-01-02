import { Controller } from '@hotwired/stimulus'

// Profile "Communication preferences" form. With both email and SMS off, disables "Save preferences"
// and shows an inline "pick at least one" message; the SMS event checkboxes are disabled while SMS is off.
export default class extends Controller {
  static targets = ['email', 'sms', 'smsEvent', 'save', 'error']

  connect () {
    this.update()
  }

  update () {
    const smsOn = this.hasSmsTarget && this.smsTarget.checked
    const noneSelected = !this.emailTarget.checked && !smsOn

    this.smsEventTargets.forEach((checkbox) => { checkbox.disabled = !smsOn })
    this.saveTarget.disabled = noneSelected
    this.errorTarget.classList.toggle('hidden', !noneSelected)
  }
}
