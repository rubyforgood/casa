# frozen_string_literal: true

require "rails_helper"

# Case lookups try the slug (the parameterized case number) before the database ID, so a link or form
# that carries an ID resolves to whichever case has that number. Everything we generate must use the slug.
RSpec.describe "Case URLs when a case number equals another case's ID", type: :request do
  let(:organization) { create(:casa_org) }
  let(:admin) { create(:casa_admin, casa_org: organization) }
  let(:volunteer) { create(:volunteer, casa_org: organization) }
  let!(:casa_case) { create(:casa_case, casa_org: organization, case_number: "CINA-1") }
  let!(:decoy) { create(:casa_case, casa_org: organization, case_number: casa_case.id.to_s) }
  let(:page) { Nokogiri::HTML(response.body) }

  before { sign_in admin }

  it "assigns a volunteer to the case whose page the form is on" do
    volunteer
    get edit_casa_case_path(casa_case)
    action = page.at_css("form[action*='case_assignments']")["action"]

    post action, params: {case_assignment: {volunteer_id: volunteer.id}}

    expect(casa_case.reload.volunteers).to contain_exactly(volunteer)
    expect(decoy.reload.volunteers).to be_empty
  end

  it "returns to the same case after activating a volunteer" do
    inactive = create(:volunteer, :inactive, casa_org: organization)
    build(:case_assignment, casa_case: casa_case, volunteer: inactive, active: false).save(validate: false)
    get edit_casa_case_path(casa_case)
    action = page.at_css("form[action*='/activate']")["action"]

    patch action

    expect(response).to redirect_to(edit_casa_case_path(casa_case))
  end

  it "copies court orders into the case whose page the dialog is on" do
    source = create(:casa_case, casa_org: organization, case_number: "CINA-2")
    create(:case_court_order, casa_case: source)
    get edit_casa_case_path(casa_case)
    segment = page.at_css("[data-copy-court-orders-casa-case-id-value]")["data-copy-court-orders-casa-case-id-value"]

    patch "/casa_cases/#{segment}/copy_court_orders", params: {case_number_cp: source.case_number}

    expect(casa_case.reload.case_court_orders.count).to eq 1
    expect(decoy.reload.case_court_orders).to be_empty
  end

  it "links to the contacted case from the volunteers list" do
    create(:case_assignment, casa_case: casa_case, volunteer: volunteer)
    create(:case_contact, casa_case: casa_case, creator: volunteer, contact_made: true)

    get volunteers_path

    links = page.css("td a[href^='/casa_cases/']").pluck("href")
    expect(links).to be_present.and all(eq(casa_case_path(casa_case)))
  end

  it "links notifications to their own case" do
    expect(YouthBirthdayNotifier.with(casa_case: casa_case).url).to eq casa_case_path(casa_case)
    expect(EmancipationChecklistReminderNotifier.with(casa_case: casa_case).url)
      .to eq casa_case_emancipation_path(casa_case)
  end
end
