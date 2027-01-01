require "rails_helper"

RSpec.describe MileageExportCsvService do
  subject { described_class.new(case_contacts).perform }

  let(:case_contacts) { CaseContact.where(id: case_contact) }
  let(:case_contact) { create(:case_contact) }

  it "creates CSV" do
    results = subject.split("\n")
    expect(results.count).to eq(2)
    expect(results[0].split(",")).to eq([
      "Contact Types",
      "Occurred At",
      "Miles Driven",
      "Casa Case Number",
      "Creator Name",
      "Supervisor Name",
      "Volunteer Address",
      "Reimbursed"
    ])
    expect(results[1].split(",").count).to eq(9)
  end

  it_behaves_like "a CSV export without per-row queries" do
    def create_export_row(org)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org: org)
      create(:address, user: volunteer)
      create(:case_contact, :wants_reimbursement, creator: volunteer, casa_case: create(:casa_case, casa_org: org))
    end

    def export_csv(org)
      MileageReport.new(org.id).to_csv
    end
  end
end
