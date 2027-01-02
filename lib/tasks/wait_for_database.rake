desc "Connect to the database, retrying briefly if it is unreachable; prerequisite of every task run by Heroku Scheduler"
task wait_for_database: :environment do
  # Bugsnag names the task that raised, which is this one, so say which task was asked for.
  Bugsnag.add_metadata(:scheduled_task, :name, Rake.application.top_level_tasks.join(" "))
  WaitForDatabaseService.new.perform
end
