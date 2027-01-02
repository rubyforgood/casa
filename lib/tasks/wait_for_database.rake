desc "Connect to the database, retrying for a few minutes if it is unreachable; prerequisite of every task run by Heroku Scheduler"
task wait_for_database: :environment do
  WaitForDatabaseService.new.perform
rescue *WaitForDatabaseService::CONNECTION_ERRORS
  # Every scheduled task fails on the same line here, so Bugsnag would group them as one error.
  # Keep one per requested task.
  requested = Rake.application.top_level_tasks.join(" ")
  Bugsnag.add_on_error(proc do |event|
    event.context = requested
    event.grouping_hash = "wait_for_database: #{requested}"
  end)
  raise
end
