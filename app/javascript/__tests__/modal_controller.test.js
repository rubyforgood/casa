/* eslint-env jest, browser */
import { Application } from '@hotwired/stimulus'
import ModalController from '../controllers/modal_controller'

describe('modal_controller', () => {
  let application

  const mount = async (openOnConnect = false) => {
    document.body.innerHTML = `
      <div data-controller="modal" data-modal-open-on-connect-value="${openOnConnect}">
        <button data-action="click->modal#open">Open</button>
        <dialog data-modal-target="dialog" data-action="click->modal#backdropClose">
          <p>Panel</p>
          <button data-action="click->modal#close">Close</button>
        </dialog>
      </div>`
    const dialog = document.querySelector('dialog')
    // jsdom doesn't implement the native dialog methods.
    dialog.showModal = jest.fn()
    dialog.close = jest.fn()
    application = new Application()
    application.register('modal', ModalController)
    await application.start()
    return dialog
  }

  afterEach(() => {
    application.stop()
    document.body.replaceChildren()
  })

  test('the buttons open and close the dialog', async () => {
    const dialog = await mount()
    expect(dialog.showModal).not.toHaveBeenCalled()
    document.querySelector('button').click()
    expect(dialog.showModal).toHaveBeenCalledTimes(1)
    dialog.querySelector('button').click()
    expect(dialog.close).toHaveBeenCalledTimes(1)
  })

  test('opens on connect when requested and only backdrop clicks dismiss it', async () => {
    const dialog = await mount(true)
    expect(dialog.showModal).toHaveBeenCalledTimes(1)
    dialog.querySelector('p').click()
    expect(dialog.close).not.toHaveBeenCalled()
    dialog.click()
    expect(dialog.close).toHaveBeenCalledTimes(1)
  })
})
