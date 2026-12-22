# Provides a means to present static pages. The only one today is the public landing page.
class StaticController < ApplicationController
  EXAMPLE_ORGANIZATIONS = ["CASA Organization #1", "CASA Organization #2"].freeze

  skip_before_action :authenticate_user!
  skip_before_action :set_current_user
  skip_before_action :set_current_organization
  skip_after_action :verify_policy_scoped # TODO: index should call policy_scope; remove this skip once it does

  layout "landing"

  def index
    redirect_to dashboard_path_from_current_role if current_user
    @casa_logos = CasaOrg.with_logo.where.not(name: EXAMPLE_ORGANIZATIONS).with_attached_logo
  end
end
