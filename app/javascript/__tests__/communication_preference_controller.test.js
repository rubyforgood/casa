/* eslint-env jest */
/**
 * @jest-environment jsdom
 */
import { Application } from '@hotwired/stimulus'
import CommunicationPreferenceController from '../controllers/communication_preference_controller'

// twilio: false mirrors the view without Twilio: a disabled SMS checkbox carrying the stored preference, no SMS events
const form = ({ email = true, sms = false, twilio = true } = {}) => `
  <form data-controller="communication-preference">
    <input type="checkbox" id="user_receive_email_notifications" ${email ? 'checked' : ''} data-communication-preference-target="email" data-action="change->communication-preference#update">
    ${twilio
      ? `<input type="checkbox" id="user_receive_sms_notifications" ${sms ? 'checked' : ''} data-communication-preference-target="sms" data-action="change->communication-preference#update">
    <input type="checkbox" class="sms-event" data-communication-preference-target="smsEvent">
    <input type="checkbox" class="sms-event" data-communication-preference-target="smsEvent">`
      : `<input type="checkbox" id="user_receive_sms_notifications" ${sms ? 'checked' : ''} disabled data-communication-preference-target="sms">`}
    <input type="submit" id="save" value="Save preferences" data-communication-preference-target="save">
    <p id="error" class="hidden" data-communication-preference-target="error">Please select at least one method of contact so we can communicate with you.</p>
  </form>`

describe('communication_preference_controller', () => {
  let application

  const mount = async (options) => {
    document.body.innerHTML = form(options)
    application = Application.start()
    application.register('communication-preference', CommunicationPreferenceController)
    await new Promise((resolve) => setTimeout(resolve, 0))
  }

  const toggle = (id, checked) => {
    const checkbox = document.getElementById(id)
    checkbox.checked = checked
    checkbox.dispatchEvent(new window.Event('change', { bubbles: true }))
  }

  const save = () => document.getElementById('save')
  const errorShown = () => !document.getElementById('error').classList.contains('hidden')
  const smsEventsDisabled = () => [...document.querySelectorAll('.sms-event')].map((checkbox) => checkbox.disabled)

  afterEach(() => {
    if (application) application.stop()
    document.body.innerHTML = ''
  })

  test.each([
    { email: true, sms: false },
    { email: false, sms: true },
    { email: true, sms: true }
  ])('keeps save enabled and hides the message with email=$email sms=$sms', async (state) => {
    await mount(state)

    expect(save().disabled).toBe(false)
    expect(errorShown()).toBe(false)
  })

  test('counts a stored SMS preference when Twilio is off and the SMS checkbox is disabled', async () => {
    await mount({ email: false, sms: true, twilio: false })

    expect(save().disabled).toBe(false)
    expect(errorShown()).toBe(false)
  })

  test('disables save and shows the inline message when both are turned off', async () => {
    await mount({ email: true, sms: false })
    toggle('user_receive_email_notifications', false)

    expect(save().disabled).toBe(true)
    expect(errorShown()).toBe(true)
  })

  test('re-enables save and hides the message when a method is turned back on', async () => {
    await mount({ email: false, sms: false })
    expect(save().disabled).toBe(true)
    expect(errorShown()).toBe(true)

    toggle('user_receive_sms_notifications', true)

    expect(save().disabled).toBe(false)
    expect(errorShown()).toBe(false)
  })

  test('disables the SMS event checkboxes while SMS is off and re-enables them when it is turned on', async () => {
    await mount({ email: true, sms: false })
    expect(smsEventsDisabled()).toEqual([true, true])

    toggle('user_receive_sms_notifications', true)
    expect(smsEventsDisabled()).toEqual([false, false])

    toggle('user_receive_sms_notifications', false)
    expect(smsEventsDisabled()).toEqual([true, true])
  })
})
