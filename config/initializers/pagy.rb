require "pagy/extras/bootstrap"
require "pagy/extras/overflow"
require "pagy/extras/size"

Pagy::DEFAULT[:size] = [1, 3, 3, 1]
Pagy::DEFAULT[:nav_class] = "pagy-bootstrap-nav"
Pagy::DEFAULT[:overflow] = :last_page
