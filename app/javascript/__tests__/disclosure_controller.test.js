/* eslint-env jest, browser */
/**
 * @jest-environment jsdom
 */
import { Application } from '@hotwired/stimulus'
import DisclosureController from '../controllers/disclosure_controller'

describe('disclosure_controller', () => {
  let application

  const mount = async ({ open = false, trigger = true, field = true } = {}) => {
    document.body.innerHTML = `
      <form data-controller="disclosure">
        <button type="button" data-action="click->disclosure#toggle"
          ${trigger ? `data-disclosure-target="trigger" aria-expanded="${open}"` : ''}>
          Show details
        </button>
        <div data-disclosure-target="panel" class="${open ? '' : 'hidden'}">Details</div>
        ${field ? `<input type="hidden" name="panel_open" data-disclosure-target="field" value="${open ? '1' : ''}">` : ''}
      </form>`
    application = Application.start()
    jest.spyOn(application, 'handleError').mockImplementation(() => {})
    application.register('disclosure', DisclosureController)
    await new Promise((resolve) => setTimeout(resolve, 0))

    return {
      button: document.querySelector('button'),
      panel: document.querySelector('[data-disclosure-target="panel"]'),
      stateField: document.querySelector('[data-disclosure-target="field"]')
    }
  }

  afterEach(() => {
    if (application) application.stop()
    document.body.innerHTML = ''
    jest.restoreAllMocks()
  })

  test('opening and closing synchronizes the panel, trigger and hidden field', async () => {
    const { button, panel, stateField } = await mount()

    button.click()
    expect(panel.classList.contains('hidden')).toBe(false)
    expect(button.getAttribute('aria-expanded')).toBe('true')
    expect(stateField.value).toBe('1')

    button.click()
    expect(panel.classList.contains('hidden')).toBe(true)
    expect(button.getAttribute('aria-expanded')).toBe('false')
    expect(stateField.value).toBe('')
    expect(application.handleError).not.toHaveBeenCalled()
  })

  test('a panel rendered open can be closed', async () => {
    const { button, panel, stateField } = await mount({ open: true })

    expect(panel.classList.contains('hidden')).toBe(false)
    expect(button.getAttribute('aria-expanded')).toBe('true')
    expect(stateField.value).toBe('1')

    button.click()
    expect(panel.classList.contains('hidden')).toBe(true)
    expect(button.getAttribute('aria-expanded')).toBe('false')
    expect(stateField.value).toBe('')
    expect(application.handleError).not.toHaveBeenCalled()
  })

  test('a missing optional field does not prevent toggling the panel and trigger', async () => {
    const { button, panel } = await mount({ field: false })

    button.click()
    expect(panel.classList.contains('hidden')).toBe(false)
    expect(button.getAttribute('aria-expanded')).toBe('true')
    button.click()
    expect(panel.classList.contains('hidden')).toBe(true)
    expect(button.getAttribute('aria-expanded')).toBe('false')
    expect(application.handleError).not.toHaveBeenCalled()
  })

  test('a missing optional trigger does not prevent toggling the panel and field', async () => {
    const { button, panel, stateField } = await mount({ trigger: false })

    button.click()
    expect(panel.classList.contains('hidden')).toBe(false)
    expect(stateField.value).toBe('1')
    button.click()
    expect(panel.classList.contains('hidden')).toBe(true)
    expect(stateField.value).toBe('')
    expect(button.hasAttribute('aria-expanded')).toBe(false)
    expect(application.handleError).not.toHaveBeenCalled()
  })

  test('the panel alone can be toggled without either optional target', async () => {
    const { button, panel } = await mount({ trigger: false, field: false })

    button.click()
    expect(panel.classList.contains('hidden')).toBe(false)
    button.click()
    expect(panel.classList.contains('hidden')).toBe(true)
    // Stimulus catches exceptions from actions, so panel state alone is not enough.
    expect(application.handleError).not.toHaveBeenCalled()
  })
})
