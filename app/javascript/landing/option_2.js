// Stimulus controllers for landing option 2 ("Product tour"). Each lives in ./option_2/ and is
// registered here with the lp2- prefix.
import CopyController from './option_2/copy_controller'
import HeroDemoController from './option_2/hero_demo_controller'
import MenuController from './option_2/menu_controller'
import ReportController from './option_2/report_controller'
import RevealController from './option_2/reveal_controller'
import TabsController from './option_2/tabs_controller'

export default function register (application) {
  application.register('lp2-copy', CopyController)
  application.register('lp2-hero-demo', HeroDemoController)
  application.register('lp2-menu', MenuController)
  application.register('lp2-report', ReportController)
  application.register('lp2-reveal', RevealController)
  application.register('lp2-tabs', TabsController)
}
