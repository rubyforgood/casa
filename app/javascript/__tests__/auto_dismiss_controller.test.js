/* eslint-env jest, browser */
import { Application } from '@hotwired/stimulus'
import AutoDismissController from '../controllers/auto_dismiss_controller'

describe('auto_dismiss_controller', () => {
  let application, message

  beforeEach(async () => {
    jest.useFakeTimers()
    document.body.innerHTML = `
      <div role="status" data-controller="auto-dismiss" data-auto-dismiss-delay-value="1000"
           data-action="mouseenter->auto-dismiss#pause mouseleave->auto-dismiss#resume
                        focusin->auto-dismiss#pause focusout->auto-dismiss#resume">
        Saved <button>Dismiss</button>
      </div>`
    message = document.querySelector('[role="status"]')
    application = new Application()
    application.register('auto-dismiss', AutoDismissController)
    await application.start()
  })

  afterEach(() => {
    application.stop()
    document.body.replaceChildren()
    jest.restoreAllMocks()
    jest.useRealTimers()
  })

  test('waits for the configured delay and fades before removal', () => {
    jest.advanceTimersByTime(999)
    expect(message.style.opacity).toBe('')
    jest.advanceTimersByTime(1)
    expect(message.style.opacity).toBe('0')
    expect(message.isConnected).toBe(true)
    jest.runOnlyPendingTimers()
    expect(message.isConnected).toBe(false)
  })

  test.each([
    ['mouseenter', 'mouseleave'],
    ['focusin', 'focusout']
  ])('%s pauses dismissal and %s starts a fresh delay', (pause, resume) => {
    const target = pause === 'focusin' ? message.querySelector('button') : message
    jest.advanceTimersByTime(500)
    target.dispatchEvent(new Event(pause, { bubbles: true }))
    jest.advanceTimersByTime(1500)
    expect(message.isConnected).toBe(true)
    target.dispatchEvent(new Event(resume, { bubbles: true }))
    jest.advanceTimersByTime(999)
    expect(message.style.opacity).toBe('')
    jest.advanceTimersByTime(1)
    expect(message.style.opacity).toBe('0')
  })

  test('reduced motion skips the fade without shortening the reading time', () => {
    jest.spyOn(window, 'matchMedia').mockImplementation(query => ({
      matches: query === '(prefers-reduced-motion: reduce)'
    }))
    jest.advanceTimersByTime(999)
    expect(message.isConnected).toBe(true)
    jest.advanceTimersByTime(1)
    expect(message.isConnected).toBe(false)
  })
})
