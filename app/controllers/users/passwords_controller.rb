class Users::PasswordsController < Devise::PasswordsController
  include ApplicationHelper
  include PhoneNumberHelper
  include SmsBodyHelper
  include RecoversFromStaleForm

  layout "casa_auth"

  def create
    @email = params.dig(resource_name, :email)
    @phone_number = params.dig(resource_name, :phone_number)
    @resource = @email.blank? ? User.find_by(phone_number: @phone_number) : User.find_by(email: @email)

    unless valid_params?(@email, @phone_number)
      render_error
      return if @errors
    end

    send_password
    redirect_to after_sending_reset_password_instructions_path_for(resource_name),
      notice: "If the account exists you will receive an email or SMS with instructions on how to reset your password in a few minutes."
  end

  def update
    self.resource = resource_class.reset_password_by_token(resource_params)

    yield resource if block_given?

    if resource.errors.empty?
      flash[:notice] = "Your password has been changed successfully."
      redirect_to new_session_path(resource_name)
    else
      respond_with resource
    end
  end

  private

  def render_error
    respond_with(@resource) # re-render and display any errors
    @errors = true
  end

  def send_password
    return if @resource.nil?

    send_password_reset_mail if email?
    send_password_reset_sms if phone_number?
  end

  def send_password_reset_mail
    @reset_token = @resource.send_reset_password_instructions # generate a reset token and call devise mailer
  end

  def send_password_reset_sms
    # Never text a reset link to a number the requester typed: only the account's stored number qualifies.
    return unless submitted_phone_matches_account?

    # for case where user enters ONLY a phone number, generate a new reset token to use;
    # otherwise, use the same reset token as sent by devise mailer
    @reset_token ||= @resource.generate_password_reset_token

    create_short_url
    twilio_service = TwilioService.new(@resource.casa_org)
    sms_params = {
      From: @resource.casa_org.twilio_phone_number,
      Body: password_reset_msg(@resource.display_name, @short_io_service.short_url),
      To: @resource.phone_number
    }
    twilio_service.send_sms(sms_params)
  end

  def submitted_phone_matches_account?
    stored = @resource.phone_number.to_s.gsub(/\D/, "")
    stored.present? && stored == @phone_number.to_s.gsub(/\D/, "")
  end

  def valid_params?(email, phone_number)
    return empty_fields_error if params_not_present(email, phone_number)

    valid_phone_number, error_message = valid_phone_number(phone_number)
    return invalid_phone_number_error(error_message) unless valid_phone_number

    true
  end

  def email?
    !@email.blank?
  end

  def phone_number?
    !@phone_number.blank?
  end

  def empty_fields_error
    @resource ||= resource
    @resource.errors.add(:base, "Please enter at least one field.")

    false
  end

  def invalid_phone_number_error(error_message)
    @resource.errors.add(:phone_number, error_message)

    false
  end

  def params_not_present(email, phone_number)
    email.blank? && phone_number.blank?
  end

  def user_exists
    !@resource.nil?
  end

  def no_user_found_error
    resource.errors.add(:base, "User does not exist.")

    false
  end

  def create_short_url
    @short_io_service = ShortUrlService.new
    @short_io_service.create_short_url(password_reset_url)
  end

  # The host must come from configuration, as in the reset email: request.host follows the
  # client's X-Forwarded-Host header, which would let anyone point a victim's link at their own site.
  def password_reset_url
    edit_user_password_url(
      **Rails.application.config.action_mailer.default_url_options,
      protocol: request.protocol,
      reset_password_token: @reset_token
    )
  end
end
