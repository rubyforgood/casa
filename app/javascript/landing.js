// Lean bundle for the public landing page: Stimulus only. The app bundle (application.js) pulls in
// jQuery, Turbo, Trix, DataTables and the session-timeout poller, none of which a logged-out
// marketing page needs, so the landing page gets its own entry point (see build_js.js).
//
// The page's Stimulus controllers are registered with an lp3- prefix (see ./landing/storybook.js).
import { Application } from '@hotwired/stimulus'
import registerStorybook from './landing/storybook'

const application = Application.start()

registerStorybook(application)
