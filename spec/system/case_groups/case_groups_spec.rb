require "rails_helper"

RSpec.describe "Case groups", :js, type: :system do
  let(:admin) { create(:casa_admin) }
  let(:organization) { admin.casa_org }

  it "create a case group" do
    casa_case1 = create(:casa_case)
    casa_case2 = create(:casa_case)

    sign_in admin

    visit case_groups_path
    click_on "New case group"
    fill_in "Name", with: "A family"
    find(".ts-control > input").click
    find("div.option", text: casa_case1.case_number).click
    find("div.option", text: casa_case2.case_number).click
    find("#case_group_name").click

    click_on "Submit"

    within "#case-groups" do
      expect(page).to have_text("A family")
      click_on "Edit", match: :first
    end
    fill_in "Name", with: "Another family"
    click_on "Submit"

    expect(page).to have_text("Another family")
  end

  it "remove from a case group" do
    casa_case1 = create(:casa_case)
    casa_case2 = create(:casa_case)

    sign_in admin

    visit case_groups_path
    click_on "New case group"
    fill_in "Name", with: "A family"
    find(".ts-control > input").click
    find("div.option", text: casa_case1.case_number).click
    find("div.option", text: casa_case2.case_number).click
    find("#case_group_name").click

    click_on "Submit"

    list_item_text = find_all("table li").map(&:text)
    expect(list_item_text.count).to be 2
    expect(list_item_text[0]).to match casa_case1.case_number
    expect(list_item_text[1]).to match casa_case2.case_number

    within "#case-groups" do
      click_on "Edit", match: :first
    end
    case2_selector = find(".ts-control > div.item", text: casa_case2.case_number)
    within case2_selector do
      find(".remove").click
    end
    click_on "Submit"

    expect(page).to have_text(casa_case1.case_number)

    expect(page).not_to have_text(casa_case2.case_number)
  end

  it "does not create a case group if the name is not unique" do
    casa_case = create(:casa_case)

    sign_in admin

    visit case_groups_path
    click_on "New case group"
    fill_in "Name", with: "A family"
    find(".ts-control > input").click
    find("div.option", text: casa_case.case_number).click
    find("#case_group_name").click
    click_on "Submit"

    visit case_groups_path
    click_on "New case group"
    fill_in "Name", with: "A Family "
    find(".ts-control > input").click
    find("div.option", text: casa_case.case_number).click
    find("#case_group_name").click
    click_on "Submit"

    expect(page).to have_text("Name has already been taken")

    visit case_groups_path
    expect(page).to have_text("A family").once
  end

  it "deletes a case group through the confirmation dialog" do
    create(:case_group, casa_org: organization, name: "Doomed group")

    sign_in admin

    visit case_groups_path
    expect(page).to have_text("Doomed group")

    click_on "Delete"
    within("dialog[open]") do
      expect(page).to have_text("Delete case group?")
      click_button "Delete"
    end

    expect(page).to have_text("Case group deleted!")

    expect(page).to have_no_text("Doomed group")
  end
end
