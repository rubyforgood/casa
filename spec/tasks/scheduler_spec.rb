require "rails_helper"
require "rake"

RSpec.describe "scheduler:clear_passed_dates", type: :task do
  before :all do
    Rake.application.rake_require("tasks/scheduler")
    Rake::Task.define_task(:environment)
  end

  before do
    Rake::Task["clear_passed_dates"].reenable
  end

  describe "clear_passed_dates" do
    let(:org_tokyo) { create(:casa_org, time_zone: "Asia/Tokyo") }
    let(:org_la) { create(:casa_org, time_zone: "America/Los_Angeles") }

    let(:case_tokyo) do
      create(:casa_case, casa_org: org_tokyo, court_report_status: :submitted)
    end
    let(:case_la) do
      create(:casa_case, casa_org: org_la, court_report_status: :submitted)
    end

    # At 2026-11-23 20:00:00 UTC:
    # - In Tokyo (+9): 2026-11-24 05:00:00 (tomorrow; Nov 23 hearing is now in the past)
    # - In LA (-8):    2026-11-23 12:00:00 (today at noon; Nov 23 hearing is still active)
    let(:simulated_utc) { Time.utc(2026, 11, 23, 20, 0, 0) }

    before do
      Time.use_zone(org_tokyo.time_zone_object) do
        create(:court_date, casa_case: case_tokyo, date: Time.zone.local(2026, 11, 23, 10, 0, 0))
      end
      Time.use_zone(org_la.time_zone_object) do
        create(:court_date, casa_case: case_la, date: Time.zone.local(2026, 11, 23, 14, 0, 0))
      end
    end

    it "processes each organization in its own timezone and prevents cross-tenant deadline leakage", disable_prosopite: true do
      travel_to simulated_utc do
        expect { Rake::Task["clear_passed_dates"].invoke }.to output(/Checking case due dates.../).to_stdout

        case_tokyo.reload
        case_la.reload

        # Tokyo case has no upcoming court dates as of Tokyo Nov 24 -> status cleared
        expect(case_tokyo.court_report_status).to eq("not_submitted")

        # LA case still has an active hearing today as of LA Nov 23 -> status preserved
        expect(case_la.court_report_status).to eq("submitted")
      end
    end
  end
end
