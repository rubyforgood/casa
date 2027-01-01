require "rails_helper"
require "stringio"

RSpec.describe "Edit CASA Case", type: :system do
  context "logged in as admin" do
    let(:organization) { build(:casa_org) }
    let(:other_organization) { build(:casa_org) }
    let(:admin) { create(:casa_admin, casa_org: organization) }
    let(:other_org_admin) { create(:casa_admin, casa_org: other_organization) }
    let(:casa_case) { create(:casa_case, :with_one_court_order, casa_org: organization) }
    let(:other_org_casa_case) { create(:casa_case, :with_one_court_order, casa_org: other_organization) }
    let(:contact_type_group) { create(:contact_type_group, casa_org: organization) }
    let(:other_org_contact_type_group) { create(:contact_type_group, casa_org: other_organization) }
    let!(:contact_type) { create(:contact_type, contact_type_group: contact_type_group) }
    let!(:another_contact_type) { create(:contact_type, contact_type_group: contact_type_group) }
    let!(:saved_case_contact_type) { create(:casa_case_contact_type, casa_case: casa_case, contact_type: contact_type) }
    let!(:other_org_contact_type) { create(:contact_type, contact_type_group: other_org_contact_type_group) }
    let!(:siblings_casa_cases) do
      create(:casa_case, :with_one_court_order, casa_org: organization)
      organization.casa_cases.excluding(casa_case)
    end
    let!(:other_org_siblings_casa_cases) do
      create(:casa_case, :with_one_court_order, casa_org: other_organization)
      other_organization.casa_cases.excluding(other_org_casa_case)
    end

    before { sign_in admin }

    it_behaves_like "shows court dates links"

    it "shows court orders" do
      visit edit_casa_case_path(casa_case)

      court_order = casa_case.case_court_orders.first

      expect(page).to have_text(court_order.text)
      expect(page).to have_text(court_order.implementation_status.humanize)
    end

    it "edits case", :js do
      visit casa_case_path(casa_case.id)
      click_on "Edit case details"
      select "Submitted", from: "casa_case_court_report_status"

      # Scoped: the page has a second TomSelect (the volunteer picker), so a bare .ts-control is ambiguous.
      find("#contact-type-id-selector .ts-control").click

      page.all(".ts-dropdown-content input")

      select_all_el = page.find("span[data-test=select-all-input]")
      # uncheck all contact type options
      select_all_el.click
      within ".ts-dropdown-content" do
        expect(page).to have_css(".form-check-input--unchecked", count: 3)

        expect(page).not_to have_css(".form-check-input--checked")
      end
      # check all contact type options
      select_all_el.click
      within ".ts-dropdown-content" do
        expect(page).to have_css(".form-check-input--checked", count: 3)

        expect(page).not_to have_css(".form-check-input--unchecked")
      end

      # unselect contact_type from dropdown
      find("span", text: contact_type.name).click

      page.find('button[data-action="court-order-form#add"]').click
      find("#court-orders-list-container").first("textarea").send_keys("Court Order Text One")

      within ".actions-cc" do
        click_on "Save changes"
      end
      expect(page).to have_text("Submitted")
      expect(page).to have_text("Court dates")
      expect(page).to have_text("Youth's date in care")
      expect(page).to have_text("Court Order Text One")

      expect(page).not_to have_text("Court Report Due Date")
      expect(page).not_to have_field("Court Report Due Date")
      expect(page).not_to have_text("Deactivate Case")

      expect(casa_case.contact_types).to eq [another_contact_type]
      has_checked_field? contact_type.name
    end

    it "does not display anything when not part of the organization", :js do
      visit casa_case_path(other_org_casa_case.id)
      expect(page).to have_text("Sorry, you are not authorized to perform this action.")
    end

    it "deactivates a case when part of the same organization", :js do
      visit edit_casa_case_path(casa_case)

      click_on "Deactivate CASA Case"
      click_on "Yes, deactivate"
      expect(page).to have_text("Case #{casa_case.case_number} has been deactivated")
      expect(page).to have_text("Case was deactivated on: #{I18n.l(casa_case.updated_at, format: :standard, default: nil)}")
      expect(page).to have_text("Reactivate CASA case")
      expect(page).not_to have_text("Court dates")
      expect(page).not_to have_text("Court Report Due Date")
      expect(page).not_to have_field("Court Report Due Date")
    end

    it "does not allow an admin to deactivate a case if not in an organization" do
      visit edit_casa_case_path(other_org_casa_case)
      expect(page).to have_text("Sorry, you are not authorized to perform this action.")
    end

    it "reactivates a case", :js do
      visit edit_casa_case_path(casa_case)
      click_on "Deactivate CASA Case"
      click_on "Yes, deactivate"
      click_link("Reactivate CASA case")

      expect(page).to have_text("Case #{casa_case.case_number} has been reactivated.")
      expect(page).to have_text("Deactivate CASA Case")
      expect(page).to have_text("Court dates")

      expect(page).not_to have_text("Court Report Due Date")
      expect(page).not_to have_field("Court Report Due Date")
    end

    context "when trying to assign a volunteer to a case" do
      it "is able to assign volunteers if in the same organization", :js do
        visit edit_casa_case_path(casa_case)

        expect(page).to have_content("Assign a volunteer to this case")
      end

      it "errors if trying to assign volunteers for another organization" do
        visit edit_casa_case_path(other_org_casa_case)
        expect(page).to have_text("Sorry, you are not authorized to perform this action.")
      end
    end

    context "Copy all court orders from a case" do
      # The picker is a searchable-select (TomSelect), so the native <select> is clipped out of reach
      # and Capybara's `select ... from:` cannot touch it. Drive it the way a user does.
      def pick_case_to_copy(case_number)
        find("#casa_case_siblings_casa_cases", visible: :all)
        wrapper = find("dialog[open] .ts-wrapper")
        wrapper.find(".ts-control").click
        wrapper.find("input", visible: :all).send_keys(case_number)
        find(".ts-dropdown .option", text: case_number, match: :first).click
      end

      it "does not allow access to cases not within the organization" do
        visit edit_casa_case_path(other_org_casa_case)
        expect(page).to have_text("Sorry, you are not authorized to perform this action.")
      end

      it "shows a validation error when confirming with no case selected", :js do
        visit edit_casa_case_path(casa_case)
        click_on "Copy from another case"
        click_on "Yes, copy"
        expect(page).to have_text("Choose a case to copy orders from")
      end

      it "offers the copy action without a case selected", :js do
        visit edit_casa_case_path(casa_case)
        expect(page).to have_button("Copy from another case", disabled: false)
      end

      it "containses all case from organization except current case", :js do
        visit edit_casa_case_path(casa_case)
        click_on "Copy from another case"
        within find("#casa_case_siblings_casa_cases", visible: :all) do
          siblings_casa_cases.each do |scc|
            expect(page).to have_selector("option", text: scc.case_number)
          end

          expect(page).not_to have_selector("option", text: casa_case.case_number)
        end
      end

      it "copies all court orders from selected case", :js do
        visit casa_case_path(casa_case.id)
        click_on "Edit case details"
        selected_case = siblings_casa_cases.first
        click_on "Copy from another case"
        pick_case_to_copy(selected_case.case_number)
        expect(page).to have_text("The orders are added to this case")
        click_on "Yes, copy"
        expect(page).to have_text("Court orders have been copied")
        casa_case.reload
        court_orders_text = casa_case.case_court_orders.map(&:text)
        court_orders_status = casa_case.case_court_orders.map(&:implementation_status)
        selected_case.case_court_orders.each do |orders|
          expect(court_orders_text).to include orders.text
          expect(court_orders_status).to include orders.implementation_status
        end
      end

      it "does not overwrite existing court orders", :js do
        visit casa_case_path(casa_case.id)
        click_on "Edit case details"
        selected_case = siblings_casa_cases.first
        current_orders = casa_case.case_court_orders.each(&:dup)
        click_on "Copy from another case"
        pick_case_to_copy(selected_case.case_number)
        expect(page).to have_text("The orders are added to this case")
        click_on "Yes, copy"
        expect(page).to have_text("Court orders have been copied")
        casa_case.reload
        current_orders.each do |orders|
          expect(casa_case.case_court_orders.map(&:text)).to include orders.text
        end
        expect(casa_case.case_court_orders.count).to be >= current_orders.count
      end

      it "does not move court orders from one case to another", :js do
        visit casa_case_path(casa_case.id)
        click_on "Edit case details"
        selected_case = siblings_casa_cases.first
        click_on "Copy from another case"
        pick_case_to_copy(selected_case.case_number)
        expect(page).to have_text("The orders are added to this case")
        click_on "Yes, copy"
        expect(page).to have_text("Court orders have been copied")
        casa_case.reload
        expect(selected_case.case_court_orders.count).to be > 0
      end
    end
  end

  context "logged in as supervisor" do
    let(:casa_org) { build(:casa_org) }
    let(:supervisor) { create(:supervisor, casa_org: casa_org) }
    let(:casa_case) { create(:casa_case, :with_one_court_order, casa_org: casa_org) }
    let!(:contact_type_group) { build(:contact_type_group, casa_org: casa_org) }
    let!(:contact_type_1) { create(:contact_type, name: "Youth", contact_type_group: contact_type_group) }
    let!(:contact_type_2) { build(:contact_type, name: "Supervisor", contact_type_group: contact_type_group) }
    let!(:next_year) { (Date.today.year + 1).to_s }

    before { sign_in supervisor }

    it_behaves_like "shows court dates links"

    it "edits case", :js do
      stub_twilio
      visit casa_case_path(casa_case)
      expect(page).to have_text("Court report status: Not submitted")
      visit edit_casa_case_path(casa_case)
      select "Submitted", from: "casa_case_court_report_status"

      scroll_to('button[data-action="court-order-form#add"]').click
      find("#court-orders-list-container").first("textarea").send_keys("Court Order Text One")

      select "Partially implemented", from: "casa_case[case_court_orders_attributes][0][implementation_status]"

      # The unset row still shows its prompt beside the real "Implementation status" label.
      expect(page).to have_text("Select a status")

      # Scoped: the page has a second TomSelect (the volunteer picker), so a bare .ts-control is ambiguous.
      find("#contact-type-id-selector .ts-control").click

      select_all_el = page.find("span[data-test=select-all-input]")
      # contact types load blank (nothing selected) by default
      within ".ts-dropdown-content" do
        expect(page).to have_css(".form-check-input--unchecked", count: 2)

        expect(page).not_to have_css(".form-check-input--checked")
      end
      # check all contact type options
      select_all_el.click
      within ".ts-dropdown-content" do
        expect(page).to have_css(".form-check-input--checked", count: 2)

        expect(page).not_to have_css(".form-check-input--unchecked")
      end
      # since all contact type options checked, don't need to select one
      within ".actions-cc" do
        click_on "Save changes"
      end
      has_checked_field? "Youth"
      has_no_checked_field? "Supervisor"

      expect(page).to have_text("Court dates")
      expect(page).to have_text("Youth's date in care")
      expect(page).to have_text("Court Order Text One")
      expect(page).to have_text("Partially implemented")

      expect(page).not_to have_text("Court Report Due Date")
      expect(page).not_to have_field("Court Report Due Date")
      expect(page).not_to have_field("Court Report Due Date", with: "#{next_year}-09-08")

      visit casa_case_path(casa_case)

      expect(page).to have_text("Court report status: Submitted")

      expect(page).not_to have_text("8-SEP-#{next_year}")
    end

    it "views deactivated case" do
      casa_case.deactivate
      visit edit_casa_case_path(casa_case)

      expect(page).to have_text("Case was deactivated on: #{I18n.l(casa_case.updated_at, format: :standard, default: nil)}")

      expect(page).not_to have_text("Court dates")
      expect(page).not_to have_text("Court Report Due Date")
      expect(page).not_to have_text("Youth's date in care")
      expect(page).not_to have_text("Day")
      expect(page).not_to have_text("Month")
      expect(page).not_to have_text("Year")
      expect(page).not_to have_text("Reactivate Case")
      expect(page).not_to have_text("Update Casa Case")
    end

    it "shows court orders" do
      visit edit_casa_case_path(casa_case)

      court_order = casa_case.case_court_orders.first

      expect(page).to have_text(court_order.text)
      expect(page).to have_text(court_order.implementation_status.humanize)
    end

    describe "assign and unassign a volunteer to a case" do
      let(:organization) { build(:casa_org) }
      let(:casa_case) { create(:casa_case, casa_org: organization) }
      let(:supervisor1) { build(:supervisor, casa_org: organization) }
      let!(:volunteer) { create(:volunteer, supervisor: supervisor1, casa_org: organization) }

      def sign_in_and_assign_volunteer
        sign_in supervisor1
        visit casa_case_path(casa_case.id)
        click_on "Edit case details"

        # The picker is a searchable-select; the helper drives TomSelect under :js and the plain
        # native select under rack_test, since both kinds of example call this.
        choose_typeahead_option(volunteer.display_name, select_css: "#case_assignment_casa_case_id")

        click_on "Assign volunteer"
      end

      before do
        travel_to Time.zone.local(2020, 8, 29, 4, 5, 6)
      end

      context "when a volunteer is assigned to a case" do
        it "marks the volunteer as assigned and shows the start date of the assignment", :js do
          sign_in_and_assign_volunteer
          expect(page).to have_content("Volunteer assigned to case")

          expect(casa_case.case_assignments.count).to eq 1

          unassign_button = page.find("button", text: "Unassign volunteer")
          expect(unassign_button.text).to eq "Unassign volunteer"

          assign_badge = page.find("[data-test='assignment-status']")
          expect(assign_badge.text).to eq "Assigned"
        end

        it "shows an assignment start date and no assignment end date" do
          sign_in_and_assign_volunteer

          expect(page.find("[data-test='assignment-start']").text).to eq("August 29, 2020")
          # An active assignment has no end date, so the pair is omitted entirely rather than rendered
          # with an empty value -- which showed as "Unassigned:" with nothing after the colon.
          expect(page).to have_no_css("[data-test='assignment-end']")
        end
      end

      context "when a volunteer is unassigned from a case" do
        it "marks the volunteer as unassigned and shows assignment start/end dates", :js do
          sign_in_and_assign_volunteer
          unassign_button = page.find("button", text: "Unassign volunteer")
          expect(unassign_button.text).to eq "Unassign volunteer"

          click_on "Unassign volunteer"

          # A waiting matcher, not `page.find(...).text` + `eq`: the badge is updated
          # asynchronously after the click, and reading .text snapshots whatever is rendered at
          # that instant and compares it with a plain Ruby ==, so it never retries. exact_text
          # keeps the original whole-string comparison.
          expect(page).to have_css("[data-test='assignment-status']", exact_text: "Unassigned")

          expected_start_and_end_date = "August 29, 2020"

          assignment_start = page.find("[data-test='assignment-start']").text
          assignment_end = page.find("[data-test='assignment-end']").text

          expect(assignment_start).to eq(expected_start_and_end_date)
          expect(assignment_end).to eq(expected_start_and_end_date)
        end
      end

      context "when supervisor other than volunteer's supervisor" do
        before { volunteer.update(supervisor: build(:supervisor)) }

        it "unassigns volunteer", :js do
          sign_in_and_assign_volunteer
          unassign_button = page.find("button", text: "Unassign volunteer")
          expect(unassign_button.text).to eq "Unassign volunteer"

          click_on "Unassign volunteer"

          # A waiting matcher, not `page.find(...).text` + `eq`: the badge is updated
          # asynchronously after the click, and reading .text snapshots whatever is rendered at
          # that instant and compares it with a plain Ruby ==, so it never retries. exact_text
          # keeps the original whole-string comparison.
          expect(page).to have_css("[data-test='assignment-status']", exact_text: "Unassigned")
        end
      end

      it "when can assign only active volunteer to a case" do
        create(:volunteer, casa_org: organization)
        build_stubbed(:volunteer, :inactive, casa_org: organization)

        sign_in_and_assign_volunteer

        expect(find("select[name='case_assignment[volunteer_id]']").all("option").count { |option| option[:value].present? }).to eq 1
      end
    end

    describe "case assigned to multiple volunteers" do
      let(:organization) { build(:casa_org) }
      let(:supervisor) { create(:casa_admin, casa_org: organization) }
      let(:casa_case) { create(:casa_case, casa_org: organization) }

      let!(:volunteer_1) { create(:volunteer, display_name: "AAA", casa_org: organization) }
      let!(:volunteer_2) { create(:volunteer, display_name: "BBB", casa_org: organization) }

      it "supervisor assigns multiple volunteers to the same case" do
        sign_in supervisor
        visit edit_casa_case_path(casa_case.id)

        select volunteer_1.display_name, from: "Select a volunteer"
        click_on "Assign volunteer"
        expect(page).to have_text("Volunteer assigned to case")
        expect(page).to have_text(volunteer_1.display_name)

        # Attempt to assign a second volunteer without selecting one
        click_on "Assign volunteer"
        expect(page).to have_text("Unable to assign volunteer to case: Volunteer must exist. Volunteer can't be blank.")

        select volunteer_2.display_name, from: "Select a volunteer"
        click_on "Assign volunteer"
        expect(page).to have_text("Volunteer assigned to case")
        expect(page).to have_text(volunteer_2.display_name)
      end
    end

    describe "form behavior" do
      it "displays 'Please select volunteer' in the dropdown" do
        sign_in supervisor
        visit edit_casa_case_path(casa_case.id)

        select_element = find("#case_assignment_casa_case_id")

        # Check if the default option exists and has the expected text
        expect(select_element).to have_selector("option[value='']", text: "Please select a volunteer")
      end
    end

    context "deleting court orders", :js do
      let(:casa_case) { create(:casa_case, :with_one_court_order, :with_casa_case_contact_types) }
      let(:text) { casa_case.case_court_orders.first.text }

      it "can delete a court order" do
        visit edit_casa_case_path(casa_case.case_number.parameterize)

        expect(page).to have_text(text)

        find('button[data-action="click->court-order-form#remove"]').click
        expect(page).to have_text("Are you sure you want to remove this court order? Doing so will delete all records of it unless it was included in a previous court report.")

        click_on "Yes, remove"
        expect(page).not_to have_text(text)

        within ".actions-cc" do
          click_on "Save changes"
        end
        expect(page).not_to have_text(text)
      end
    end

    context "a casa case with contact type" do
      let(:organization) { build(:casa_org) }
      let(:casa_case_with_contact_type) { create(:casa_case, :with_casa_case_contact_types, casa_org: organization) }

      it "has contact type checked" do
        contact_types = casa_case_with_contact_type.contact_types.map(&:id)
        visit edit_casa_case_path(casa_case_with_contact_type)
        all("input[type=checkbox][class~=case-contact-contact-type]").each do |checkbox|
          if contact_types.include? checkbox.value
            expect(checkbox).to be_checked
          else
            expect(checkbox).not_to be_checked
          end
        end
      end
    end

    context "when trying to assign a volunteer to a case" do
      it "is able to assign volunteers", :js do
        visit edit_casa_case_path(casa_case)

        expect(page).to have_content("Assign a volunteer to this case")
      end
    end
  end

  context "logged in as volunteer" do
    let(:volunteer) { build(:volunteer) }
    let(:casa_case) { create(:casa_case, :with_one_court_order, casa_org: volunteer.casa_org) }
    let!(:case_assignment) { create(:case_assignment, volunteer: volunteer, casa_case: casa_case) }

    let!(:court_dates) do
      [10, 30, 31, 90].map { |n| create(:court_date, casa_case: casa_case, date: n.days.ago) }
    end

    let!(:reports) do
      [5, 11, 23, 44, 91].map do |n|
        path_to_template = "app/documents/templates/default_report_template.docx"
        args = {
          volunteer_id: volunteer.id,
          case_id: casa_case.id,
          path_to_template: path_to_template
        }
        context = CaseCourtReportContext.new(args).context
        report = CaseCourtReport.new(path_to_template: path_to_template, context: context)
        casa_case.court_reports.attach(io: StringIO.new(report.generate_to_string), filename: "report#{n}.docx")
        attached_report = casa_case.latest_court_report
        attached_report.created_at = n.days.ago
        attached_report.save!
        attached_report
      end
    end

    let!(:siblings_casa_cases) do
      organization = volunteer.casa_org
      casa_case2 = create(:casa_case, :with_one_court_order, casa_org: organization)
      create(:case_assignment, volunteer: volunteer, casa_case: casa_case2)
      organization.casa_cases.excluding(casa_case)
    end

    before { sign_in volunteer }

    it_behaves_like "shows court dates links"

    it "views attached court reports" do
      visit edit_casa_case_path(casa_case)

      # test court dates with reports get the correct ones
      [[0, 1], [2, 3], [3, 4]].each do |di, ri|
        expect(page).to have_link("(Attached Report)", href: rails_blob_path(reports[ri], disposition: "attachment"))
        expect(page).to have_link(I18n.l(court_dates[di].date, format: :full, default: nil))
      end

      # and that the one with no report still gets one
      expect(page).to have_link(I18n.l(court_dates[1].date, format: :full, default: nil))
      expect(page).to have_text(I18n.l(court_dates[1].date, format: :full, default: nil))
    end

    it "shows court orders" do
      visit edit_casa_case_path(casa_case)

      court_order = casa_case.case_court_orders.first

      expect(page).to have_text(court_order.text)
      expect(page).to have_text(court_order.implementation_status.humanize)
    end

    it "edits case" do
      visit casa_case_path(casa_case)
      expect(page).to have_text("Court report status: Not submitted")
      visit edit_casa_case_path(casa_case)
      select "Submitted", from: "casa_case_court_report_status"
      within ".actions-cc" do
        click_on "Save changes"
      end

      expect(page).to have_css('button[data-action="court-order-form#add"]')

      expect(page).not_to have_field("Court Report Due Date")
      expect(page).not_to have_text("Youth's date in care")
      expect(page).not_to have_text("Deactivate Case")

      visit casa_case_path(casa_case)
      expect(page).to have_text("Court report status: Submitted")
    end

    it "adds a standard court order", :js do
      create(:standard_court_order, value: "Family therapy", casa_org: volunteer.casa_org)

      visit edit_casa_case_path(casa_case)
      select("Family therapy", from: "Court order type")
      click_button("Add a court order")

      textarea = all("textarea.court-order-text-entry").last
      expect(textarea.value).to eq("Family therapy")
    end

    it "only lists standard court orders for the current organization" do
      create(:standard_court_order, value: "Org court order", casa_org: volunteer.casa_org)
      create(:standard_court_order, value: "Other org court order", casa_org: create(:casa_org))

      visit edit_casa_case_path(casa_case)

      expect(page).to have_select("Court order type", with_options: ["Org court order"])
      expect(page).not_to have_select("Court order type", with_options: ["Other org court order"])
    end

    it "adds a custom court order", :js do
      visit edit_casa_case_path(casa_case)
      click_button("Add a court order")

      textarea = all("textarea.court-order-text-entry").last
      expect(textarea.value).to eq("")
    end

    context "Copy all court orders from a case" do
      # The picker is a searchable-select (TomSelect), so the native <select> is clipped out of reach
      # and Capybara's `select ... from:` cannot touch it. Drive it the way a user does.
      def pick_case_to_copy(case_number)
        find("#casa_case_siblings_casa_cases", visible: :all)
        wrapper = find("dialog[open] .ts-wrapper")
        wrapper.find(".ts-control").click
        wrapper.find("input", visible: :all).send_keys(case_number)
        find(".ts-dropdown .option", text: case_number, match: :first).click
      end

      it "shows a validation error when confirming with no case selected", :js do
        visit edit_casa_case_path(casa_case)
        click_on "Copy from another case"
        click_on "Yes, copy"
        expect(page).to have_text("Choose a case to copy orders from")
      end

      it "offers the copy action without a case selected", :js do
        visit edit_casa_case_path(casa_case)
        expect(page).to have_button("Copy from another case", disabled: false)
      end

      it "copy button and select shouldn't be visible when a volunteer only has one case", :js do
        volunteer = build(:volunteer)
        casa_case = create(:casa_case, :with_one_court_order, casa_org: volunteer.casa_org)
        create(:case_assignment, volunteer: volunteer, casa_case: casa_case)
        visit edit_casa_case_path(casa_case)
        expect(page).not_to have_button("Copy from another case")
        expect(page).not_to have_selector("#casa_case_siblings_casa_cases")
      end

      it "containses all cases associated to current volunteer except current case", :js do
        visit edit_casa_case_path(casa_case)
        click_on "Copy from another case"
        within find("#casa_case_siblings_casa_cases", visible: :all) do
          siblings_casa_cases.each do |scc|
            expect(page).to have_selector("option", text: scc.case_number)
          end
          expect(page).not_to have_selector("option", text: casa_case.case_number)
        end
      end

      it "copies all court orders from selected case", :js do
        visit casa_case_path(casa_case.id)
        click_on "Edit case details"
        selected_case = siblings_casa_cases.first
        click_on "Copy from another case"
        pick_case_to_copy(selected_case.case_number)
        expect(page).to have_text("The orders are added to this case")
        click_on "Yes, copy"
        expect(page).to have_text("Court orders have been copied")
        casa_case.reload
        court_orders_text = casa_case.case_court_orders.map(&:text)
        court_orders_status = casa_case.case_court_orders.map(&:implementation_status)
        selected_case.case_court_orders.each do |orders|
          expect(court_orders_text).to include orders.text
          expect(court_orders_status).to include orders.implementation_status
        end
      end

      it "does not overwrite existing court orders", :js do
        visit casa_case_path(casa_case.id)
        click_on "Edit case details"
        selected_case = siblings_casa_cases.first
        current_orders = casa_case.case_court_orders.each(&:dup)
        click_on "Copy from another case"
        pick_case_to_copy(selected_case.case_number)
        expect(page).to have_text("The orders are added to this case")
        click_on "Yes, copy"
        expect(page).to have_text("Court orders have been copied")
        casa_case.reload
        current_orders.each do |orders|
          expect(casa_case.case_court_orders.map(&:text)).to include orders.text
        end
        expect(casa_case.case_court_orders.count).to be >= current_orders.count
      end

      it "does not move court orders from one case to another", :js do
        visit casa_case_path(casa_case.id)
        click_on "Edit case details"
        selected_case = siblings_casa_cases.first
        click_on "Copy from another case"
        pick_case_to_copy(selected_case.case_number)
        expect(page).to have_text("The orders are added to this case")
        click_on "Yes, copy"
        expect(page).to have_text("Court orders have been copied")
        casa_case.reload
        expect(selected_case.case_court_orders.count).to be > 0
      end
    end
  end
end
