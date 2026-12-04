import { Application } from '@hotwired/stimulus'
import CourtReportController from '../controllers/court_report_controller'

describe('CourtReportController', () => {
  let application

  beforeEach(() => {
    application = Application.start()
    application.register('court-report', CourtReportController)
  })

  afterEach(() => {
    application.stop()
    document.body.innerHTML = ''
  })

  test('preserves server-rendered endDate and does not set browser timeZone on connect without caseSelect', async () => {
    document.body.innerHTML = `
      <div data-controller="court-report">
        <form data-court-report-target="form">
          <input type="hidden" name="time_zone" value="" data-court-report-target="timeZone" />
          <input type="date" name="end_date" value="2025-10-23" data-court-report-target="endDate" />
        </form>
      </div>
    `
    await Promise.resolve()

    expect(document.querySelector('[data-court-report-target="endDate"]').value).toBe('2025-10-23')
    expect(document.querySelector('[data-court-report-target="timeZone"]').value).toBe('')
  })

  test('fills startDate from data-start-date and endDate from data-default-value on case selection', async () => {
    document.body.innerHTML = `
      <div data-controller="court-report">
        <form data-court-report-target="form">
          <select data-court-report-target="caseSelect" data-action="change->court-report#caseChanged">
            <option value="">Select case number</option>
            <option value="CINA-1" data-start-date="2025-10-01">CINA-1</option>
          </select>
          <input type="date" name="start_date" value="" data-court-report-target="startDate" />
          <input type="date" name="end_date" value="" data-court-report-target="endDate" data-default-value="2025-10-23" />
        </form>
      </div>
    `
    await Promise.resolve()

    const select = document.querySelector('[data-court-report-target="caseSelect"]')
    const startDate = document.querySelector('[data-court-report-target="startDate"]')
    const endDate = document.querySelector('[data-court-report-target="endDate"]')

    expect(startDate.value).toBe('')
    expect(endDate.value).toBe('')

    select.value = 'CINA-1'
    select.dispatchEvent(new window.Event('change'))

    expect(startDate.value).toBe('2025-10-01')
    expect(endDate.value).toBe('2025-10-23')

    select.value = ''
    select.dispatchEvent(new window.Event('change'))

    expect(startDate.value).toBe('')
    expect(endDate.value).toBe('')
  })
})
