/* eslint-env jest */
/**
 * @jest-environment jsdom
 */
import { Application } from '@hotwired/stimulus'
import CourtReportController from '../controllers/court_report_controller'

describe('court_report_controller', () => {
  let application

  const mount = async () => {
    document.body.innerHTML = `
      <div data-controller="court-report">
        <form action="/case_court_reports/generate" data-court-report-target="form">
          <div data-court-report-target="error" class="hidden"></div>
          <input type="hidden" name="case_number" value="CINA-1">
          <button type="submit" data-action="court-report#generate" data-court-report-target="submit">Generate</button>
        </form>
      </div>`
    application = Application.start()
    application.register('court-report', CourtReportController)
    await new Promise((resolve) => setTimeout(resolve, 0))
  }

  const generate = async () => {
    document.querySelector('button').click()
    await new Promise((resolve) => setTimeout(resolve, 0))
  }

  const errorText = () => document.querySelector('[data-court-report-target="error"]').textContent

  afterEach(() => {
    if (application) application.stop()
    document.body.innerHTML = ''
    delete window.fetch
  })

  test('asks the user to reload when the server rejects a stale page with a non-JSON 422', async () => {
    window.fetch = jest.fn().mockResolvedValue({
      status: 422,
      json: () => Promise.reject(new SyntaxError('Unexpected token < in JSON'))
    })
    await mount()
    await generate()

    expect(errorText()).toBe('Your page expired. Please reload the page and try again.')
  })

  test('shows the reason a 401 gives in its error', async () => {
    window.fetch = jest.fn().mockResolvedValue({
      status: 401,
      json: () => Promise.resolve({ error: 'Sorry, you are not authorized to perform this action.' })
    })
    await mount()
    await generate()

    expect(errorText()).toBe('Sorry, you are not authorized to perform this action.')
  })

  test('asks the user to reload when a 401 has no usable message', async () => {
    window.fetch = jest.fn().mockResolvedValue({
      status: 401,
      json: () => Promise.reject(new SyntaxError('Unexpected end of JSON input'))
    })
    await mount()
    await generate()

    expect(errorText()).toBe('Your page expired. Please reload the page and try again.')
  })

  test('shows the error the server sent when there is one', async () => {
    window.fetch = jest.fn().mockResolvedValue({
      status: 404,
      json: () => Promise.resolve({ status: 'not_found', error_messages: '<p>Report CINA-1 is not found.</p>' })
    })
    await mount()
    await generate()

    expect(errorText()).toBe('Report CINA-1 is not found.')
  })

  test('shows a generic error for other non-JSON failures', async () => {
    window.fetch = jest.fn().mockResolvedValue({
      status: 500,
      json: () => Promise.reject(new SyntaxError('Unexpected token < in JSON'))
    })
    await mount()
    await generate()

    expect(errorText()).toBe('Something went wrong generating the report. Please try again.')
  })
})
