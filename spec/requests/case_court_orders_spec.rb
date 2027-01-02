require "rails_helper"

RSpec.describe "/case_court_orders", type: :request do
  let(:user) { build(:casa_admin) }
  let(:case_court_order) { build(:case_court_order) }

  before do
    sign_in user
    casa_case = create(:casa_case)
    casa_case.case_court_orders << case_court_order
  end

  describe "DELETE /destroy" do
    subject(:request) do
      delete case_court_order_url(case_court_order)

      response
    end

    it { is_expected.to be_successful }

    it "deletes the court order" do
      expect { request }.to change(CaseCourtOrder, :count).from(1).to(0)
    end
  end
end

RSpec.describe "Volunteer access to court orders", type: :request do
  let(:casa_org) { create(:casa_org) }
  let(:volunteer) { create(:volunteer, casa_org: casa_org) }
  let(:assigned_case) { create(:casa_case, casa_org: casa_org) }
  let(:unassigned_case) { create(:casa_case, casa_org: casa_org) }
  let!(:assigned_order) { create(:case_court_order, casa_case: assigned_case, text: "assigned order") }
  let!(:unassigned_order) { create(:case_court_order, casa_case: unassigned_case, text: "unassigned order") }

  before do
    create(:case_assignment, volunteer: volunteer, casa_case: assigned_case)
    sign_in volunteer
  end

  def copy(from:, to:)
    patch copy_court_orders_casa_case_path(to), params: {case_number_cp: from.case_number}, as: :js
  end

  shared_examples "no access to the other case" do
    it "cannot copy its court orders into an assigned case" do
      expect { copy(from: unassigned_case, to: assigned_case) }.not_to change(CaseCourtOrder, :count)
      expect(response).to have_http_status(:not_found)
    end

    it "cannot copy court orders into it" do
      expect { copy(from: assigned_case, to: unassigned_case) }.not_to change(CaseCourtOrder, :count)
      expect(response).not_to be_successful
    end

    it "cannot delete its court orders" do
      expect { delete case_court_order_path(unassigned_order) }.not_to change(CaseCourtOrder, :count)
      expect(response).not_to be_successful
    end
  end

  context "when the volunteer was never assigned to the case" do
    include_examples "no access to the other case"
  end

  context "when the volunteer's assignment to the case is inactive" do
    before { create(:case_assignment, volunteer: volunteer, casa_case: unassigned_case, active: false) }

    include_examples "no access to the other case"
  end

  context "when the volunteer is assigned to both cases" do
    before { create(:case_assignment, volunteer: volunteer, casa_case: unassigned_case) }

    it "can copy court orders between them" do
      expect { copy(from: unassigned_case, to: assigned_case) }.to change { assigned_case.case_court_orders.count }.by(1)
      expect(response).to be_successful
    end

    it "does not link the copy to the source case's court date" do
      court_date = create(:court_date, casa_case: unassigned_case)
      unassigned_order.update!(court_date: court_date)

      copy(from: unassigned_case, to: assigned_case)

      copied = CaseCourtOrder.where(casa_case: assigned_case).order(:id).last
      expect(copied).to have_attributes(text: "unassigned order", court_date: nil)
      expect(court_date.case_court_orders.reload).to contain_exactly(unassigned_order)
    end
  end

  it "can delete a court order of an assigned case" do
    expect { delete case_court_order_path(assigned_order) }.to change(CaseCourtOrder, :count).by(-1)
    expect(response).to be_successful
  end

  context "when the user is a supervisor" do
    before { sign_in create(:supervisor, casa_org: casa_org) }

    it "can copy and delete court orders of any case in the org" do
      expect { copy(from: unassigned_case, to: assigned_case) }.to change { assigned_case.case_court_orders.count }.by(1)
      expect { delete case_court_order_path(unassigned_order) }.to change(CaseCourtOrder, :count).by(-1)
    end
  end
end
