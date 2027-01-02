class NotificationsController < ApplicationController
  layout "casa_app"

  after_action :verify_authorized
  skip_after_action :verify_policy_scoped # TODO: index should call policy_scope; remove this skip once it does
  before_action :set_notification, only: %i[mark_as_read]

  def index
    authorize Noticed::Notification, policy_class: NotificationPolicy

    @deploy_time = Health.instance.latest_deploy_time
    notifications = current_user.visible_notifications.newest_first.order(id: :desc)
    count = notifications.count
    page = params[:page].to_i.clamp(1, [(count.to_f / Pagy::DEFAULT[:limit]).ceil, 1].max)
    @pagy, @notifications = pagy(notifications.preload(:event), count: count, page: page)
    @patch_notes = patch_notes_for_page(notifications)
  end

  def mark_as_read
    authorize @notification, policy_class: NotificationPolicy

    @notification.mark_as_read unless @notification.read?
    redirect_to @notification.event.url
  end

  private

  def patch_notes_for_page(notifications)
    return PatchNote.none unless @deploy_time

    notes = PatchNote.notes_available_for_user(current_user).includes(:patch_note_type)
    return notes if @pagy.pages == 1 || notes.empty?

    # Show the notes once, after the last notification at or after the deploy (or first on page 1).
    newer_count = notifications.where(created_at: @deploy_time..).count
    (@pagy.from..@pagy.to).cover?([newer_count, 1].max) ? notes : PatchNote.none
  end

  def set_notification
    @notification = current_user.notifications.find(params[:id])
  end
end
