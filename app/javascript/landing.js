// Lean bundle for the public landing page: Stimulus only. The app bundle (application.js) pulls in
// jQuery, Turbo, Trix, DataTables and the session-timeout poller, none of which a logged-out
// marketing page needs, so the landing page gets its own entry point (see build_js.js).
//
// Each candidate landing page (design review) registers its own controllers, prefixed lp1- .. lp4-.
import { Application } from '@hotwired/stimulus'
import registerOption1 from './landing/option_1'
import registerOption2 from './landing/option_2'
import registerOption3 from './landing/option_3'
import registerOption4 from './landing/option_4'

const application = Application.start()

;[registerOption1, registerOption2, registerOption3, registerOption4].forEach(register => register(application))
