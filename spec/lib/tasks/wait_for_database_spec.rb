require "rails_helper"
require "rake"

RSpec.describe "wait_for_database rake task" do
  before(:all) do
    Rails.application.load_tasks if Rake::Task.tasks.empty?
  end

  # A task that raised raises again each time it is invoked until it is reenabled, so a failure
  # here must not reach the specs of the other tasks.
  around do |example|
    tasks = %w[wait_for_database send_supervisor_digest].map { |name| Rake::Task[name] }
    tasks.each(&:reenable)
    example.run
    tasks.each(&:reenable)
  end

  %w[
    clear_passed_dates
    court_report_due_reminder
    emancipation_checklist_reminder
    expire_case_contact_drafts
    prune_login_activities
    send_case_contact_types_reminder
    send_learning_hour_reports
    send_no_contact_made_reminder
    send_supervisor_digest
    volunteer_birthday_reminder
    youth_birthday_reminder
  ].each do |name|
    it "runs before #{name}" do
      expect(Rake::Task[name].prerequisites).to include("wait_for_database")
    end
  end

  it "tells Bugsnag which task was asked for" do
    allow(Rake.application).to receive(:top_level_tasks).and_return(["send_supervisor_digest"])
    allow(Bugsnag).to receive(:add_metadata)

    Rake::Task["wait_for_database"].invoke

    expect(Bugsnag).to have_received(:add_metadata).with(:scheduled_task, :name, "send_supervisor_digest")
  end

  it "stops a scheduled task before it does any work when the database stays down" do
    allow_any_instance_of(WaitForDatabaseService).to receive(:perform).and_raise(ActiveRecord::ConnectionNotEstablished)
    allow(SupervisorWeeklyDigest).to receive(:new)

    expect { Rake::Task["send_supervisor_digest"].invoke }.to raise_error(ActiveRecord::ConnectionNotEstablished)
    expect(SupervisorWeeklyDigest).not_to have_received(:new)
  end
end
