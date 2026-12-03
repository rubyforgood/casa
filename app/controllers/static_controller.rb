# Provides a means to present static pages that still use the site layout
class StaticController < ApplicationController
  # Candidate landing pages under design review (see config/routes.rb). Remove with the
  # landing_preview action once one of them replaces static#index.
  LANDING_OPTIONS = {
    1 => "Warm and human",
    2 => "Product tour",
    3 => "Storybook",
    4 => "Bold mission"
  }.freeze

  skip_before_action :authenticate_user!
  skip_before_action :set_current_user
  skip_before_action :set_current_organization
  skip_after_action :verify_policy_scoped # TODO: index should call policy_scope; remove this skip once it does
  skip_after_action :verify_authorized, only: :landing_preview

  layout false

  def index
    redirect_to dashboard_path_from_current_role if current_user
    @casa_logos = CasaOrg.with_logo
  end

  # Renders one candidate landing page in the shared `landing` layout. Unlike #index it does not
  # redirect signed-in users, so the options can be compared while logged in. `?chrome=0` hides the
  # option switcher (for clean screenshots).
  def landing_preview
    @landing_preview = params[:option].to_i
    raise ActionController::RoutingError, "Unknown landing option" unless LANDING_OPTIONS.key?(@landing_preview)

    @show_preview_switcher = params[:chrome] != "0"
    @casa_logos = CasaOrg.with_logo
    render "static/landing_options/option_#{@landing_preview}", layout: "landing"
  end
end
