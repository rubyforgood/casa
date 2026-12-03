// Stimulus controllers for landing option 3 ("Storybook"). Each lives in ./option_3/ and is
// registered with the lp3- prefix.
import OnceController from './option_3/once_controller'
import CopyController from './option_3/copy_controller'
import DialogController from './option_3/dialog_controller'

export default function register (application) {
  application.register('lp3-once', OnceController)
  application.register('lp3-copy', CopyController)
  application.register('lp3-dialog', DialogController)
}
