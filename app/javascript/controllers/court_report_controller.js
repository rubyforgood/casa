import { Controller } from '@hotwired/stimulus'

// Generates a court report (docx) from the case-show modal. It posts the date
// range to the JSON endpoint (Rails wraps the flat body under case_court_report),
// shows a spinner while the docx is built, then opens the download in a new tab.
// The Tailwind + Stimulus replacement for the legacy jQuery handleGenerateReport.

export default class extends Controller {
  static targets = ['form', 'timeZone', 'spinner', 'submit', 'error', 'startDate', 'endDate', 'caseSelect']

  connect () {
    if (this.hasCaseSelectTarget) {
      // The range belongs to a case, so BOTH fields stay empty until one is chosen -- a pre-filled
      // end date beside an empty start date is what read as broken. A case selected on load (a
      // volunteer with one case) fills both, since `change` never fires for a server-rendered
      // `selected` option.
      this.applyCaseDefault(this.caseSelectTarget)
    }
  }

  // "Ending at" uses the server-rendered organization-local Date.current (stored on data-default-value
  // when the index modal starts blank) so browser timezone skew never shifts the report end date.
  fillEndDate () {
    if (this.hasEndDateTarget && this.endDateTarget.dataset.defaultValue) {
      this.endDateTarget.value = this.endDateTarget.dataset.defaultValue
    }
  }

  // Autofills "Starting from" with the picked case's own default (its last hearing, or when the case
  // was opened in CASA) -- carried on each <option> as data-start-date, since the default is per-case
  // and the case is chosen in this modal. Read off the native <select>, which TomSelect keeps in sync,
  // rather than TomSelect's internal option data.
  caseChanged (event) {
    this.applyCaseDefault(event.target)
  }

  // Both ends of the range follow the case, together: a case gives "Starting from" its last hearing
  // (or the day it was opened) and "Ending at" today, and no case leaves both empty -- including after
  // the selection is cleared, since a stray date range for no case is worse than none.
  applyCaseDefault (select) {
    const option = select.selectedOptions[0]
    const startDate = option && option.dataset.startDate

    if (startDate) {
      if (this.hasStartDateTarget) this.startDateTarget.value = startDate
      this.fillEndDate()
    } else {
      if (this.hasStartDateTarget) this.startDateTarget.value = ''
      if (this.hasEndDateTarget) this.endDateTarget.value = ''
    }
  }

  async generate (event) {
    event.preventDefault()
    const form = this.formTarget
    if (!form.reportValidity()) return

    this.setBusy(true)
    try {
      const response = await window.fetch(form.action, {
        method: 'POST',
        headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
        body: JSON.stringify(Object.fromEntries(new window.FormData(form)))
      })
      const data = await response.json()
      if (data.status !== 'ok') {
        this.showError(data.error_messages)
        return
      }
      window.open(data.link, '_blank')
    } catch (error) {
      this.showError('Something went wrong generating the report. Please try again.')
    } finally {
      this.setBusy(false)
    }
  }

  setBusy (busy) {
    if (this.hasSpinnerTarget) this.spinnerTarget.classList.toggle('hidden', !busy)
    if (this.hasSubmitTarget) this.submitTarget.disabled = busy
  }

  showError (html) {
    if (this.hasErrorTarget) {
      this.errorTarget.innerHTML = html
      this.errorTarget.classList.remove('hidden')
    }
  }
}
