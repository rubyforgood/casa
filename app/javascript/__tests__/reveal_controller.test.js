/* eslint-env jest, browser */
import { Application } from '@hotwired/stimulus'
import RevealController from '../controllers/reveal_controller'

describe('reveal_controller', () => {
  let application

  afterEach(() => {
    application.stop()
    document.body.replaceChildren()
  })

  test('each click toggles the configured class on every item from its initial state', async () => {
    document.body.innerHTML = `
      <div data-controller="reveal" data-reveal-hidden-class="is-hidden">
        <input type="checkbox" data-action="click->reveal#toggle">
        <p data-reveal-target="item" class="is-hidden">Warning</p>
        <p data-reveal-target="item">Hint</p>
      </div>`
    application = new Application()
    application.register('reveal', RevealController)
    await application.start()

    const checkbox = document.querySelector('input')
    const hidden = () => Array.from(document.querySelectorAll('p'), item => item.classList.contains('is-hidden'))
    expect(hidden()).toEqual([true, false])
    checkbox.click()
    expect(hidden()).toEqual([false, true])
    checkbox.click()
    expect(hidden()).toEqual([true, false])
  })
})
