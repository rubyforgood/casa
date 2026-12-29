class HealthController < ApplicationController
  skip_before_action :authenticate_user!
  skip_after_action :verify_authorized
  skip_after_action :verify_policy_scoped

  # Public ops health check. HTML renders a minimal, self-contained status page; JSON
  # returns the latest deploy time (consumed by uptime monitors). Activity charts have
  # moved to the authenticated all-CASA "Metrics" console and the per-chapter "Analytics"
  # page (see MetricsReport), so this public endpoint exposes no cross-org data.
  def index
    respond_to do |format|
      format.html { render :index, layout: false }
      format.json { render json: {latest_deploy_time: Health.instance.latest_deploy_time} }
    end
  end
end
