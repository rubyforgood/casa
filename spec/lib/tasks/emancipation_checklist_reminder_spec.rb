require "rails_helper"
require "rake"

RSpec.describe "emancipation_checklist_reminder rake task" do
  before(:all) do
    Rails.application.load_tasks if Rake::Task.tasks.empty?
  end

  before(:each) do
    Rake::Task["emancipation_checklist_reminder"].reenable
    travel_to today
  end

  subject(:run_task) { Rake::Task["emancipation_checklist_reminder"].invoke }

  let!(:assignment) { create(:case_assignment) }

  context "when today is the 1st of the month" do
    let(:today) { Date.new(2022, 10, 1) }

    it "notifies the volunteer" do
      expect { run_task }.to change { assignment.volunteer.notifications.count }.by(1)
    end
  end

  context "when today is not the 1st of the month" do
    let(:today) { Date.new(2022, 10, 2) }

    it "does not notify" do
      expect { run_task }.not_to change(Noticed::Notification, :count)
    end

    context "when FORCE=true" do
      before do
        stub_const("ENV", ENV.to_h.merge("FORCE" => "true"))
      end

      it "notifies the volunteer" do
        expect { run_task }.to change { assignment.volunteer.notifications.count }.by(1)
      end
    end
  end
end
