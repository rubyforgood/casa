require "rails_helper"

RSpec.describe Deployment::CreateDefaultStandardCourtOrdersService do
  describe "#create_defaults" do
    let!(:casa_org_1) { create(:casa_org) }
    let!(:casa_org_2) { create(:casa_org) }

    it "creates the default standard court orders for each organization" do
      stub_const("Deployment::CreateDefaultStandardCourtOrdersService::DEFAULT_STANDARD_COURT_ORDERS",
        ["Default 1", "Default 2"])

      described_class.new.create_defaults

      expect(casa_org_1.standard_court_orders.pluck(:value)).to match_array(["Default 1", "Default 2"])
      expect(casa_org_2.standard_court_orders.pluck(:value)).to match_array(["Default 1", "Default 2"])
    end

    it "does not duplicate existing standard court orders" do
      described_class.new.create_defaults

      expect { described_class.new.create_defaults }
        .not_to change { casa_org_1.standard_court_orders.count }
    end
  end
end
