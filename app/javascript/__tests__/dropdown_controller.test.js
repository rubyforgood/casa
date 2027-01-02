/* eslint-env jest, browser */
import { Application } from '@hotwired/stimulus'
import DropdownController from '../controllers/dropdown_controller'

describe('dropdown_controller', () => {
  let application, first, second

  beforeEach(async () => {
    document.body.innerHTML = `
      <details data-controller="dropdown"><summary>Account</summary><button>Profile</button></details>
      <details data-controller="dropdown"><summary>Help</summary></details>
      <details open><summary>More information</summary></details>`
    first = document.querySelector('details')
    second = first.nextElementSibling
    application = new Application()
    application.register('dropdown', DropdownController)
    await application.start()
    first.open = true
  })

  afterEach(async () => {
    document.body.replaceChildren()
    // Let Stimulus disconnect the document click listeners before stopping.
    await Promise.resolve()
    application.stop()
  })

  test('opening a menu closes the previous menu but leaves other details alone', () => {
    second.open = true
    second.dispatchEvent(new Event('toggle'))
    expect(first.open).toBe(false)
    expect(second.open).toBe(true)
    expect(document.querySelector('details:not([data-controller])').open).toBe(true)
  })

  test('clicking outside closes the menu, clicking inside keeps it open', () => {
    first.querySelector('button').click()
    expect(first.open).toBe(true)
    document.body.click()
    expect(first.open).toBe(false)
  })

  test('Escape from a menu item closes the menu and returns focus to its summary', () => {
    const item = first.querySelector('button')
    item.focus()
    item.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown', bubbles: true }))
    expect(first.open).toBe(true)
    expect(document.activeElement).toBe(item)
    item.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }))
    expect(first.open).toBe(false)
    expect(document.activeElement).toBe(first.querySelector('summary'))
  })
})
