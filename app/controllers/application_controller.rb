class ApplicationController < ActionController::Base
  # Shown (with a 503, via public/503.html) when Postgres is unreachable -- "connection refused"
  # during a DB restart/maintenance/failover. See ApplicationController#database_unavailable.
  DATABASE_UNAVAILABLE_MESSAGE = "We're having trouble reaching the database, please try again in a minute."
  DEFAULT_TIME_ZONE = "America/New_York"

  include Pundit::Authorization
  include Pagy::Backend
  include Organizational
  include Users::TimeZone

  protect_from_forgery with: :exception
  around_action :set_organization_time_zone
  before_action :store_user_location!, if: :storable_location?
  before_action :authenticate_user!
  before_action :set_current_user
  before_action :set_timeout_duration
  before_action :set_current_organization
  before_action :set_active_banner
  after_action :verify_authorized, except: :index, unless: :devise_controller?
  after_action :verify_policy_scoped, only: :index, unless: :devise_controller?

  rescue_from Pundit::NotAuthorizedError, with: :not_authorized
  rescue_from Organizational::UnknownOrganization, with: :not_authorized
  rescue_from ActionController::UnknownFormat, with: :unsupported_media_type
  rescue_from ActiveRecord::RecordNotFound, with: :record_not_found
  # "Connection refused" means the web dyno could not reach Postgres at all (restart, maintenance,
  # failover). Render a 503 instead of the generic 500 so clients -- including the case contact
  # form's autosave, which reads the status -- can tell "try again shortly" from a real bug.
  # ConnectionTimeoutError is a subclass of ConnectionNotEstablished, so this covers both.
  rescue_from ActiveRecord::ConnectionNotEstablished, with: :database_unavailable

  impersonates :user

  def after_sign_in_path_for(resource_or_scope)
    stored_location_for(resource_or_scope) || super
  end

  def after_sign_out_path_for(resource_or_scope)
    session[:user_return_to] = nil
    if resource_or_scope == :all_casa_admin
      new_all_casa_admin_session_path
    else
      root_path
    end
  end

  def set_active_banner
    return nil unless request.format.html?
    return nil unless current_organization

    @active_banner = current_organization.banners.active.first

    @active_banner = nil if session[:dismissed_banner] == @active_banner&.id
    @active_banner = nil if @active_banner&.expired?
  end

  protected

  def handle_short_url(url_list)
    hash_of_short_urls = {}
    url_list.each_with_index { |val, index|
      # call short io service to shorten url
      # create an entry in hash if api is success
      short_io_service = ShortUrlService.new
      response = short_io_service.create_short_url(val)
      short_url = short_io_service.short_url
      hash_of_short_urls[index] = (response.code == 201 || response.code == 200) ? short_url : nil
    }
    hash_of_short_urls
  end

  # volunteer/supervisor/casa_admin controller uses to send SMS
  # returns appropriate flash notice for SMS
  def deliver_sms_to(resource, body_msg)
    if resource.phone_number.blank? || !resource.casa_org.twilio_enabled?
      return "blank"
    end

    body = body_msg
    to = resource.phone_number
    from = current_user.casa_org.twilio_phone_number

    @twilio = TwilioService.new(current_user.casa_org)
    req_params = {
      From: from,
      Body: body,
      To: to
    }

    begin
      twilio_res = @twilio.send_sms(req_params)
      twilio_res.error_code.nil? ? "sent" : "error"
    rescue Twilio::REST::RestError => error
      @error = error
      "error"
    rescue # unverfied error isnt picked up by Twilio::Rest::RestError
      # https://www.twilio.com/docs/errors/21608
      @error = "Phone number is unverifiied"
      "error"
    end
  end

  def sms_acct_creation_notice(resource_name, sms_status)
    case sms_status
    when "blank"
      "New #{resource_name} created successfully."
    when "error"
      "New #{resource_name} created successfully. SMS not sent. Error: #{@error}."
    when "sent"
      "New #{resource_name} created successfully. SMS has been sent!"
    end
  end

  def store_referring_location
    if request.referer && !request.referer.end_with?("users/sign_in") && params[:ignore_referer].blank?
      session[:return_to] = request.referer
    end
  end

  def redirect_back_to_referer(fallback_location:)
    redirect_to(session[:return_to] || fallback_location)
  end

  private

  def set_organization_time_zone(&block)
    if current_organization
      current_organization.with_time_zone(&block)
    else
      Time.use_zone(DEFAULT_TIME_ZONE, &block)
    end
  end

  # Allows us to not specify respond_to formats in json-only controller or action.
  # Same behavior as when a request format is not defined in a respond_to block.
  def force_json_format
    raise ActionController::UnknownFormat unless request.format.json?
  end

  def store_user_location!
    # the current URL can be accessed from a session
    store_location_for(:user, request.fullpath)
  end

  def storable_location?
    request.get? && is_navigational_format? && !devise_controller? && !request.xhr?
  end

  def set_current_user
    RequestStore.store[:current_user] = current_user
  end

  def set_timeout_duration
    return unless current_user

    @timeout_duration = current_user.timeout_in
  end

  def set_current_organization
    RequestStore.store[:current_organization] = current_organization
  end

  def not_authorized
    message = "Sorry, you are not authorized to perform this action."
    respond_to do |format|
      format.json do
        render json: {error: message}, status: :unauthorized
      end
      format.any do
        session[:user_return_to] = nil
        # :alert, not :notice. An authorization failure is not a success, and shared/_flashes maps
        # :notice to the green success variant -- so this rendered a permission error as a success,
        # and success messages now auto-dismiss, which would have quietly thrown it away.
        flash[:alert] = message
        redirect_to(root_url)
      end
    end
  end

  def record_not_found
    respond_to do |format|
      format.json { render json: {error: "Record not found"}, status: :not_found }
      format.any { render file: Rails.public_path.join("404.html"), status: :not_found, layout: false }
    end
  end

  def database_unavailable(exception)
    # rescue_from swallows the exception before Scout's error middleware sees it, so report it
    # explicitly or database outages would disappear from Scout.
    ScoutApm::Error.capture(exception)
    response.set_header("Retry-After", "60")
    respond_to do |format|
      format.json { render json: {error: DATABASE_UNAVAILABLE_MESSAGE}, status: :service_unavailable }
      format.any { render file: Rails.public_path.join("503.html"), status: :service_unavailable, layout: false }
    end
  end

  def unsupported_media_type
    respond_to do |format|
      format.json do
        render json: {error: "json unsupported"}, status: :unsupported_media_type
      end
      format.any do
        flash[:alert] = "Page not found"
        redirect_back_or_to root_url
      end
    end
  end

  def check_unconfirmed_email_notice(user)
    notice = "#{user.role} was successfully updated."
    if user.saved_changes.include?("unconfirmed_email")
      notice += " Confirmation Email Sent."
    end
    notice
  end
end
