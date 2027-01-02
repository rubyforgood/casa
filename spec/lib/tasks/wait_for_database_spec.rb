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

  developer_tasks = %w[test_checker wait_for_database]
  scheduled_tasks = Rails.root.glob("lib/tasks/*.rake").flat_map { |file| file.read.scan(/^task[ (]+[:"']?(\w+)/).flatten } - developer_tasks

  it "finds the scheduled tasks" do
    expect(scheduled_tasks).to include("emancipation_checklist_reminder", "clear_passed_dates")
  end

  scheduled_tasks.each do |name|
    it "runs before #{name}" do
      expect(Rake::Task[name].prerequisites).to include("wait_for_database")
    end
  end

  it "keeps the outages of each requested task apart in Bugsnag" do
    allow(Rake.application).to receive(:top_level_tasks).and_return(["send_supervisor_digest"])
    allow_any_instance_of(WaitForDatabaseService).to receive(:perform).and_raise(ActiveRecord::ConnectionNotEstablished)
    callback = nil
    allow(Bugsnag).to receive(:add_on_error) { |on_error| callback = on_error }

    expect { Rake::Task["wait_for_database"].invoke }.to raise_error(ActiveRecord::ConnectionNotEstablished)

    event = Struct.new(:context, :grouping_hash).new
    callback.call(event)
    expect(event.context).to eq("send_supervisor_digest")
    expect(event.grouping_hash).to eq("wait_for_database: send_supervisor_digest")
  end

  it "stops a scheduled task before it does any work when the database stays down" do
    allow(Bugsnag).to receive(:add_on_error)
    allow_any_instance_of(WaitForDatabaseService).to receive(:perform).and_raise(ActiveRecord::ConnectionNotEstablished)
    allow(SupervisorWeeklyDigest).to receive(:new)

    expect { Rake::Task["send_supervisor_digest"].invoke }.to raise_error(ActiveRecord::ConnectionNotEstablished)
    expect(SupervisorWeeklyDigest).not_to have_received(:new)
  end
end
