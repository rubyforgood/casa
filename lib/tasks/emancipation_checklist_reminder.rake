desc "Create a notification for volunteers with transition aged youth to utilize the Emancipation Checklist; run by Heroku Scheduler, only acts on the 1st"
task emancipation_checklist_reminder: :wait_for_database do
  next unless Time.now.utc.to_date.day == 1 || ENV["FORCE"] == "true"

  EmancipationChecklistReminderService.new.send_reminders
end
