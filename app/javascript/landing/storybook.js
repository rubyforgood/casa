// Stimulus controllers for the landing page ("Storybook"). Each lives in ./storybook/ and is
// registered with the lp3- prefix.
import OnceController from './storybook/once_controller'
import CopyController from './storybook/copy_controller'
import DialogController from './storybook/dialog_controller'

export default function register (application) {
  application.register('lp3-once', OnceController)
  application.register('lp3-copy', CopyController)
  application.register('lp3-dialog', DialogController)
}
