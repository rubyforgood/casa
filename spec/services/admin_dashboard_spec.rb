require "rails_helper"

RSpec.describe AdminDashboard do
  describe "#next_court_dates" do
    context "with organization in Asia/Tokyo (positive UTC offset)" do
      let(:org_tokyo) { create(:casa_org, time_zone: "Asia/Tokyo") }
      let(:dashboard) { described_class.new(org_tokyo) }
      let(:casa_case) { create(:casa_case, casa_org: org_tokyo) }

      # 10:00 AM JST on 2026-11-23 -> raw DB timestamp is 2026-11-22 15:00:00 UTC
      let(:simulated_time) { Time.find_zone!("Asia/Tokyo").local(2026, 11, 23, 10, 0, 0) }

      before do
        Time.use_zone(org_tokyo.time_zone_object) do
          create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 11, 23, 14, 0, 0))
        end
      end

      it "includes court dates scheduled for today even when stored on the previous UTC calendar day" do
        travel_to simulated_time do
          org_tokyo.with_time_zone do
            expect(dashboard.next_court_dates[casa_case.id]).not_to be_nil
          end
        end
      end
    end

    context "with organization in America/Los_Angeles (negative UTC offset)" do
      let(:org_la) { create(:casa_org, time_zone: "America/Los_Angeles") }
      let(:dashboard) { described_class.new(org_la) }
      let(:casa_case) { create(:casa_case, casa_org: org_la) }

      # Local evening: 5:00 PM PST on 2026-11-23 -> UTC has advanced to 2026-11-24 01:00:00 UTC
      let(:simulated_time) { Time.find_zone!("America/Los_Angeles").local(2026, 11, 23, 17, 0, 0) }

      before do
        Time.use_zone(org_la.time_zone_object) do
          create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 11, 23, 9, 0, 0))
        end
      end

      it "includes court dates scheduled for today even when the UTC server clock has reached tomorrow" do
        travel_to simulated_time do
          org_la.with_time_zone do
            expect(dashboard.next_court_dates[casa_case.id]).not_to be_nil
          end
        end
      end
    end

    context "with past court dates" do
      let(:org) { create(:casa_org, time_zone: "America/New_York") }
      let(:dashboard) { described_class.new(org) }
      let(:casa_case) { create(:casa_case, casa_org: org) }
      let(:frozen_time) { Time.find_zone!("America/New_York").local(2026, 11, 23, 12, 0, 0) }

      before do
        Time.use_zone(org.time_zone_object) do
          create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 11, 22, 14, 0, 0))
        end
      end

      it "excludes court dates from previous calendar days" do
        travel_to frozen_time do
          org.with_time_zone do
            expect(dashboard.next_court_dates[casa_case.id]).to be_nil
          end
        end
      end
    end
  end
end
