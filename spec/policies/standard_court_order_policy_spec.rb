require "rails_helper"

RSpec.describe StandardCourtOrderPolicy do
  subject { described_class }

  let(:organization) { build(:casa_org) }
  let(:other_organization) { build(:casa_org) }
  let(:standard_court_order) { build(:standard_court_order, casa_org: organization) }
  let(:casa_admin) { build(:casa_admin, casa_org: organization) }
  let(:other_org_casa_admin) { build(:casa_admin, casa_org: other_organization) }
  let(:supervisor) { build(:supervisor, casa_org: organization) }
  let(:volunteer) { build(:volunteer, casa_org: organization) }

  permissions :create?, :new?, :update?, :edit?, :destroy? do
    it "permits a casa admin of the same organization" do
      expect(subject).to permit(casa_admin, standard_court_order)
    end

    it "does not permit a casa admin of another organization" do
      expect(subject).not_to permit(other_org_casa_admin, standard_court_order)
    end

    it "does not permit a supervisor" do
      expect(subject).not_to permit(supervisor, standard_court_order)
    end

    it "does not permit a volunteer" do
      expect(subject).not_to permit(volunteer, standard_court_order)
    end
  end
end
