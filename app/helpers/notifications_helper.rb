module NotificationsHelper
  def read_when_seen_notifications
    %w[YouthBirthdayNotifier::Notification VolunteerBirthdayNotifier::Notification EmancipationChecklistReminderNotifier::Notification]
  end

  # Split the current page in memory. Adding WHERE clauses would paginate each group separately.
  def notifications_after_and_including_deploy(notifications, deploy_time = Health.instance.latest_deploy_time)
    return [] unless deploy_time

    notifications.select { |notification| notification.created_at >= deploy_time }
  end

  def notifications_before_deploy(notifications, deploy_time = Health.instance.latest_deploy_time)
    return notifications unless deploy_time

    notifications.select { |notification| notification.created_at < deploy_time }
  end

  def patch_notes_as_hash_keyed_by_type_name(patch_notes)
    patch_notes_hash = {}

    patch_notes.each do |patch_note|
      patch_note_type_name = patch_note.patch_note_type.name

      unless patch_notes_hash.has_key?(patch_note_type_name)
        patch_notes_hash[patch_note_type_name] = []
      end

      patch_notes_hash[patch_note_type_name].push(patch_note.note)
    end

    patch_notes_hash
  end
end
