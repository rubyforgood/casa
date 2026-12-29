require "rails_helper"

RSpec.describe "Standard court orders", type: :system do
  let!(:organization) { create(:casa_org) }
  let!(:admin) { create(:casa_admin, casa_org: organization) }

  before { sign_in admin }

  it "lets an admin create, edit, and delete a standard court order from organization settings" do
    visit edit_casa_org_path(organization)
    click_link "New standard court order"

    fill_in "Standard court order", with: "Substance Abuse Treatment"
    click_button "Submit"

    expect(page).to have_text("Standard court order was successfully created.")
    expect(page).to have_text("Substance Abuse Treatment")

    visit edit_casa_org_path(organization)
    within("#standard-court-orders-table") do
      click_link "Edit"
    end

    fill_in "Standard court order", with: "Updated substance abuse treatment"
    click_button "Submit"

    expect(page).to have_text("Standard court order was successfully updated.")
    expect(page).to have_text("Updated substance abuse treatment")

    visit edit_casa_org_path(organization)
    within("#standard-court-orders-table") do
      click_button "Delete"
      click_button "Delete standard court order"
    end

    expect(page).to have_text("Standard court order was successfully deleted.")
    expect(page).not_to have_text("Updated substance abuse treatment")
  end

  it "rejects a blank standard court order" do
    visit new_standard_court_order_path

    fill_in "Standard court order", with: ""
    click_button "Submit"

    expect(page).to have_text("Value can't be blank")
  end
end
