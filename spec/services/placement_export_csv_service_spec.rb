require "rails_helper"
require "factory_bot_rails"

RSpec.describe PlacementExportCsvService do
  it "creates a Placements CSV with placement headers" do
    casa_org = create(:casa_org, name: "Fake Name", display_name: "Fake Display Name")
    placement_type = create(:placement_type, casa_org: casa_org)
    creator = create(:user)
    create(:placement, creator: creator, placement_type: placement_type)

    csv_headers = "Casa Org,Casa Case Number,Placement Type,Placement Started At,Created At,Creator Name\n"
    result = PlacementExportCsvService.new(casa_org: casa_org).perform
    expect(result).to start_with(csv_headers)
  end

  it_behaves_like "a CSV export without per-row queries" do
    def create_export_row(org)
      create(:placement, casa_case: create(:casa_case, casa_org: org),
        creator: create(:user, casa_org: org), placement_type: create(:placement_type, casa_org: org))
    end

    def export_csv(org)
      described_class.new(casa_org: org).perform
    end
  end
end
