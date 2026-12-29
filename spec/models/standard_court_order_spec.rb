require "rails_helper"

RSpec.describe StandardCourtOrder, type: :model do
  subject { build(:standard_court_order) }

  it { is_expected.to belong_to(:casa_org) }
  it { is_expected.to validate_presence_of(:value) }
  it { is_expected.to validate_uniqueness_of(:value).scoped_to(:casa_org_id).case_insensitive }

  describe ".generate_for_org!" do
    let(:casa_org) { create(:casa_org) }

    it "creates the default standard court orders for the organization" do
      expect { described_class.generate_for_org!(casa_org) }
        .to change { casa_org.standard_court_orders.count }
        .by(described_class::DEFAULT_STANDARD_COURT_ORDERS.length)

      expect(casa_org.standard_court_orders.pluck(:value))
        .to match_array(described_class::DEFAULT_STANDARD_COURT_ORDERS)
    end

    it "is idempotent" do
      described_class.generate_for_org!(casa_org)

      expect { described_class.generate_for_org!(casa_org) }
        .not_to change { casa_org.standard_court_orders.count }
    end
  end
end
