require "rails_helper"

RSpec.describe CasaCasesController, type: :controller do
  let(:organization) { create(:casa_org, time_zone: "Asia/Tokyo") }
  let(:admin) { create(:casa_admin, casa_org: organization) }

  before do
    sign_in admin
  end

  describe "#order_casa_cases" do
    let(:simulated_time) { Time.find_zone!("Asia/Tokyo").local(2026, 11, 23, 10, 0, 0) }

    let!(:case_today) { create(:casa_case, casa_org: organization, case_number: "CASE-TODAY") }
    let!(:case_future) { create(:casa_case, casa_org: organization, case_number: "CASE-FUTURE") }
    let!(:case_none) { create(:casa_case, casa_org: organization, case_number: "CASE-NONE") }

    before do
      Time.use_zone(organization.time_zone_object) do
        create(:court_date, casa_case: case_today, date: Time.zone.local(2026, 11, 23, 14, 0, 0))
        create(:court_date, casa_case: case_future, date: Time.zone.local(2026, 11, 30, 10, 0, 0))
      end
    end

    it "orders cases by next court date using organization-local start of day" do
      travel_to simulated_time do
        controller.instance_variable_set(:@sort, "next_court_date")
        controller.instance_variable_set(:@direction, "asc")

        ordered_cases = controller.send(:order_casa_cases, organization.casa_cases)

        expect(ordered_cases.to_a).to eq([case_today, case_future, case_none])
      end
    end
  end
end
