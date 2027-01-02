require "rails_helper"

RSpec.describe "volunteers/edit", type: :system do
  describe "updating volunteer personal data" do
    context "with valid data" do
      it "updates successfully" do
        organization = create(:casa_org)
        admin = create(:casa_admin, casa_org_id: organization.id)
        volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)

        sign_in admin
        visit edit_volunteer_path(volunteer)

        fill_in "volunteer_display_name", with: "Kamisato Ayato"
        fill_in "volunteer_phone_number", with: "+14163248967"
        fill_in "volunteer_date_of_birth", with: Date.new(1998, 7, 1)
        click_on "Submit"

        expect(page).to have_text "Volunteer was successfully updated."
      end
    end

    context "with invalid data" do
      context "shows error for invalid phone number" do
        it "shows error message for phone number < 12 digits" do
          organization = create(:casa_org)
          admin = create(:casa_admin, casa_org_id: organization.id)
          volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)

          sign_in admin
          visit edit_volunteer_path(volunteer)

          fill_in "volunteer_phone_number", with: "+141632489"
          click_on "Submit"
          expect(page).to have_text "Phone number must be 10 digits or 12 digits including country code (+1)"
        end

        it "shows error message for phone number > 12 digits" do
          organization = create(:casa_org)
          admin = create(:casa_admin, casa_org_id: organization.id)
          volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)

          sign_in admin
          visit edit_volunteer_path(volunteer)

          fill_in "volunteer_phone_number", with: "+141632180923"
          click_on "Submit"

          expect(page).to have_text "Phone number must be 10 digits or 12 digits including country code (+1)"
        end

        it "shows error message for bad phone number" do
          organization = create(:casa_org)
          admin = create(:casa_admin, casa_org_id: organization.id)
          volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)

          sign_in admin
          visit edit_volunteer_path(volunteer)

          fill_in "volunteer_phone_number", with: "+141632u809o"
          click_on "Submit"

          expect(page).to have_text "Phone number must be 10 digits or 12 digits including country code (+1)"
        end

        it "shows error message for phone number without country code" do
          organization = create(:casa_org)
          admin = create(:casa_admin, casa_org_id: organization.id)
          volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)

          sign_in admin
          visit edit_volunteer_path(volunteer)

          fill_in "volunteer_phone_number", with: "+24163218092"
          click_on "Submit"

          expect(page).to have_text "Phone number must be 10 digits or 12 digits including country code (+1)"
        end

        it "shows error message for invalid date of birth" do
          organization = create(:casa_org)
          admin = create(:casa_admin, casa_org_id: organization.id)
          volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)

          sign_in admin
          visit edit_volunteer_path(volunteer)

          fill_in "volunteer_date_of_birth", with: 5.days.from_now
          click_on "Submit"

          expect(page).to have_text "Date of birth must be in the past."
        end
      end

      it "shows error message for duplicate email" do
        organization = create(:casa_org)
        admin = create(:casa_admin, casa_org_id: organization.id)
        volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
        volunteer.supervisor = build(:supervisor)

        sign_in admin
        visit edit_volunteer_path(volunteer)

        fill_in "volunteer_display_name", with: "Kamisato Ayato"
        fill_in "volunteer_email", with: admin.email
        fill_in "volunteer_display_name", with: "Mickey Mouse"
        click_on "Submit"

        expect(page).to have_text "already been taken"
      end

      it "shows error message for empty fields" do
        organization = create(:casa_org)
        admin = create(:casa_admin, casa_org_id: organization.id)
        volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
        volunteer.supervisor = create(:supervisor)

        sign_in admin
        visit edit_volunteer_path(volunteer)

        fill_in "volunteer_email", with: ""
        fill_in "volunteer_display_name", with: ""
        click_on "Submit"

        expect(page).to have_text "can't be blank"
      end
    end
  end

  describe "updating a volunteer's email" do
    context "with a valid email" do
      it "updates the volunteer email immediately" do
        organization = create(:casa_org)
        admin = create(:casa_admin, casa_org: organization)
        volunteer = create(:volunteer, :with_assigned_supervisor, casa_org: organization)
        old_email = volunteer.email

        sign_in admin
        visit edit_volunteer_path(volunteer)

        fill_in "Email", with: "newemail@example.com"
        click_on "Submit"

        expect(page).to have_text "Volunteer was successfully updated."
        expect(page).to have_field("Email", with: "newemail@example.com")
        expect(volunteer.reload.email).to eq("newemail@example.com")
        expect(volunteer.unconfirmed_email).to be_nil
        expect(volunteer.old_emails).to eq([old_email])
        expect(ActionMailer::Base.deliveries.count).to eq(0)

        expect(page).not_to have_field("Email", with: old_email)
      end
    end
  end

  it "saves the user as inactive, but only if the admin confirms", :js do
    organization = create(:casa_org)
    admin = create(:casa_admin, casa_org: organization)
    volunteer = create(:volunteer, :with_assigned_supervisor, casa_org: organization)

    sign_in admin
    visit edit_volunteer_path(volunteer)

    dismiss_confirm do
      scroll_to(".actions")
      click_on "Deactivate volunteer"
    end
    expect(page).not_to have_text("Volunteer was deactivated on")

    accept_confirm do
      click_on "Deactivate volunteer"
    end
    expect(page).to have_text("Volunteer was deactivated on")

    expect(volunteer.reload).not_to be_active
  end

  it "allows an admin to reactivate a volunteer" do
    organization = create(:casa_org)
    admin = create(:casa_admin, casa_org: organization)
    inactive_volunteer = build(:volunteer, casa_org: organization)
    inactive_volunteer.deactivate

    sign_in admin

    visit edit_volunteer_path(inactive_volunteer)

    click_on "Activate volunteer"

    expect(inactive_volunteer.reload).to be_active

    expect(page).not_to have_text("Volunteer was deactivated on")
  end

  it "allows the admin to unassign a volunteer from a supervisor" do
    organization = create(:casa_org)
    supervisor = build(:supervisor, display_name: "Haka Haka", casa_org: organization)
    volunteer = create(:volunteer, display_name: "Bolu Bolu", supervisor: supervisor, casa_org: organization)
    admin = create(:casa_admin, casa_org: organization)

    sign_in admin
    visit edit_volunteer_path(volunteer)

    expect(page).to have_content("Current supervisor: Haka Haka")

    click_on "Unassign from supervisor"

    expect(page).to have_content("Bolu Bolu was unassigned from Haka Haka")
  end

  it "shows the admin the option to assign an unassigned volunteer to a different active supervisor" do
    organization = create(:casa_org)
    volunteer = create(:volunteer, casa_org: organization)
    deactivated_supervisor = build(:supervisor, active: false, casa_org: organization, display_name: "Inactive Supervisor")
    active_supervisor = create(:supervisor, active: true, casa_org: organization, display_name: "Active Supervisor")
    admin = create(:casa_admin, casa_org: organization)

    sign_in admin
    visit edit_volunteer_path(volunteer)

    # The leading "" is the blank option the searchable picker loads with -- it no longer pre-selects
    # whichever supervisor happens to sort first.
    expect(page).to have_select("supervisor_volunteer[supervisor_id]", options: ["", active_supervisor.display_name])
    expect(page).to have_content("Select a supervisor")
    expect(page).to have_content("Assign a supervisor")

    expect(page).not_to have_select("supervisor_volunteer[supervisor_id]", with_options: [deactivated_supervisor.display_name])
  end

  context "when the volunteer is unassigned from all of their cases" do
    it "does not show any active assignment status in the Manage Cases section" do
      organization = create(:casa_org)
      admin = create(:casa_admin, casa_org_id: organization.id)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
      casa_case_1 = create(:casa_case, casa_org: organization, case_number: "CINA1")
      casa_case_2 = create(:casa_case, casa_org: organization, case_number: "CINA2")
      create(:case_assignment, volunteer: volunteer, casa_case: casa_case_1)
      create(:case_assignment, volunteer: volunteer, casa_case: casa_case_2)
      casa_case_1.update!(active: false)
      casa_case_2.update!(active: false)

      sign_in admin
      visit edit_volunteer_path(volunteer)

      within "#manage_cases" do
        expect(page).not_to have_content("Volunteer is Active")
      end
    end

    it "shows the unassigned cases in the Manage Cases section" do
      organization = create(:casa_org)
      admin = create(:casa_admin, casa_org_id: organization.id)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
      casa_case_1 = create(:casa_case, casa_org: organization, case_number: "CINA1")
      casa_case_2 = create(:casa_case, casa_org: organization, case_number: "CINA2")
      case_assignment_1 = create(:case_assignment, volunteer: volunteer, casa_case: casa_case_1)
      case_assignment_2 = create(:case_assignment, volunteer: volunteer, casa_case: casa_case_2)
      casa_case_1.update!(active: false)
      casa_case_2.update!(active: false)

      sign_in admin
      visit edit_volunteer_path(volunteer)

      within "#case_assignment_#{case_assignment_1.id}" do
        expect(page).to have_link("CINA1", href: "/casa_cases/#{casa_case_1.case_number.parameterize}")
      end

      within "#case_assignment_#{case_assignment_2.id}" do
        expect(page).to have_link("CINA2", href: "/casa_cases/#{casa_case_2.case_number.parameterize}")
      end
    end

    it "shows assignment status as 'Volunteer is Unassigned' for each unassigned case" do
      organization = create(:casa_org)
      admin = create(:casa_admin, casa_org_id: organization.id)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
      casa_case_1 = create(:casa_case, casa_org: organization, case_number: "CINA1")
      casa_case_2 = create(:casa_case, casa_org: organization, case_number: "CINA2")
      case_assignment_1 = build(:case_assignment, volunteer: volunteer, casa_case: casa_case_1)
      case_assignment_2 = build(:case_assignment, volunteer: volunteer, casa_case: casa_case_2)

      case_assignment_1.active = false
      case_assignment_2.active = false
      case_assignment_1.save
      case_assignment_2.save

      sign_in admin
      visit edit_volunteer_path(volunteer)

      within "#case_assignment_#{case_assignment_1.id}" do
        expect(page).to have_content("Volunteer is Unassigned")
      end

      within "#case_assignment_#{case_assignment_2.id}" do
        expect(page).to have_content("Volunteer is Unassigned")
      end
    end
  end

  context "with a deactivated case" do
    it "displays inactive message" do
      organization = create(:casa_org)
      admin = create(:casa_admin, casa_org_id: organization.id)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
      deactivated_casa_case = create(:casa_case, active: false, casa_org: volunteer.casa_org, volunteers: [volunteer])

      sign_in admin
      visit edit_volunteer_path(volunteer)

      expect(page).to have_text "Case was deactivated on: #{I18n.l(deactivated_casa_case.updated_at, format: :standard, default: nil)}"
    end
  end

  context "when volunteer is assigned to multiple cases" do
    it "supervisor assigns multiple cases to the same volunteer" do
      casa_org = build(:casa_org)
      supervisor = create(:casa_admin, casa_org: casa_org)
      volunteer = create(:volunteer, casa_org: casa_org, display_name: "AAA")
      casa_case_1 = create(:casa_case, casa_org: casa_org, case_number: "CINA1")
      casa_case_2 = create(:casa_case, casa_org: casa_org, case_number: "CINA2")

      sign_in supervisor
      visit edit_volunteer_path(volunteer)

      select casa_case_1.case_number, from: "Select a case"
      click_on "Assign case"
      expect(page).to have_text("Volunteer assigned to case")
      expect(page).to have_text(casa_case_1.case_number)

      select casa_case_2.case_number, from: "Select a case"
      click_on "Assign case"
      expect(page).to have_text("Volunteer assigned to case")
      expect(page).to have_text(casa_case_2.case_number)
    end
  end

  context "with previously assigned cases" do
    it "shows the unassign button for assigned cases and not for unassigned cases" do
      casa_org = build(:casa_org)
      supervisor = create(:casa_admin, casa_org: casa_org)
      volunteer = create(:volunteer, casa_org: casa_org, display_name: "AAA")
      casa_case_1 = build(:casa_case, casa_org: casa_org, case_number: "CINA1")
      casa_case_2 = build(:casa_case, casa_org: casa_org, case_number: "CINA2")
      assignment1 = volunteer.case_assignments.create(casa_case: casa_case_1, active: true)
      assignment2 = volunteer.case_assignments.create(casa_case: casa_case_2, active: false)

      sign_in supervisor
      visit edit_volunteer_path(volunteer)

      within("#case_assignment_#{assignment1.id}") do
        expect(page).to have_text(casa_case_1.case_number)
        expect(page).to have_button("Unassign case")
      end

      within("#case_assignment_#{assignment2.id}") do
        expect(page).to have_text(casa_case_2.case_number)

        expect(page).not_to have_button("Unassign case")
      end

      select casa_case_2.case_number, from: "Select a case"
      click_on "Assign case"

      within("#case_assignment_#{assignment2.id}") do
        expect(page).to have_text(casa_case_2.case_number)
        expect(page).to have_button("Unassign case")
      end
    end
  end

  describe "inactive case visibility" do
    it "supervisor does not have inactive cases as an option to assign to a volunteer" do
      organization = build(:casa_org)
      active_casa_case = create(:casa_case, casa_org: organization, case_number: "ACTIVE")
      inactive_casa_case = create(:casa_case, casa_org: organization, active: false, case_number: "INACTIVE")
      volunteer = create(:volunteer, display_name: "Awesome Volunteer", casa_org: organization)
      supervisor = build(:casa_admin, casa_org: organization)

      sign_in supervisor
      visit edit_volunteer_path(volunteer)

      expect(page).to have_content(active_casa_case.case_number)

      expect(page).not_to have_content(inactive_casa_case.case_number)
    end
  end

  describe "reassigned case visibility" do
    it "lists a case reassigned to another volunteer under Assigned, not Not Assigned" do
      organization = create(:casa_org)
      reassigned_case = create(:casa_case, casa_org: organization, case_number: "REASSIGNED")
      create(:case_assignment, :inactive, casa_case: reassigned_case, volunteer: create(:volunteer, casa_org: organization))
      create(:case_assignment, casa_case: reassigned_case, volunteer: create(:volunteer, casa_org: organization))
      volunteer = create(:volunteer, casa_org: organization)
      admin = create(:casa_admin, casa_org: organization)

      sign_in admin
      visit edit_volunteer_path(volunteer)

      expect(page).to have_css("optgroup[label='Assigned'] option", text: reassigned_case.case_number)
      expect(page).to have_no_css("optgroup[label='Not Assigned'] option", text: reassigned_case.case_number)
    end
  end

  describe "resend invite" do
    it "allows a supervisor resend invitation to a volunteer" do
      organization = create(:casa_org)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
      supervisor = create(:supervisor, casa_org: organization)

      sign_in supervisor
      visit edit_volunteer_path(volunteer)

      click_on "Resend invitation"

      expect(page).to have_content("Invitation sent")

      deliveries = ActionMailer::Base.deliveries
      expect(deliveries.count).to eq(1)
      expect(deliveries.last.subject).to have_text "CASA console invitation instructions"
    end
  end

  it "allows an administrator resend invitation to a volunteer" do
    organization = create(:casa_org)
    volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
    admin = create(:casa_admin, casa_org: organization)

    sign_in admin
    visit edit_volunteer_path(volunteer)

    click_on "Resend invitation"

    expect(page).to have_content("Invitation sent")

    deliveries = ActionMailer::Base.deliveries
    expect(deliveries.count).to eq(1)
    expect(deliveries.last.subject).to have_text "CASA console invitation instructions"
  end

  describe "Send Reactivation (SMS)" do
    it "allows admin to send a reactivation SMS to a volunteer if their org has twilio enabled" do
      organization = create(:casa_org, twilio_enabled: true)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
      admin = create(:casa_admin, casa_org: organization)

      sign_in admin
      visit edit_volunteer_path(volunteer)

      expect(page).to have_content("Send reactivation alert (SMS)")
      expect(page).to have_selector("#twilio_enabled")

      expect(page).not_to have_content("Enable Twilio")
    end

    context "admin's organization does not have twilio enabled" do
      it "shows the SMS button with a Twilio-enable hint" do
        org_twilio = create(:casa_org, twilio_enabled: false)
        admin_twilio = create(:casa_admin, casa_org: org_twilio)
        volunteer_twilio = create(:volunteer, casa_org: org_twilio)

        sign_in admin_twilio
        visit edit_volunteer_path(volunteer_twilio)

        expect(page).to have_content("Send reactivation alert (SMS)")
        expect(page).to have_selector("#twilio_disabled")
        expect(page).to have_selector("#twilio_disabled[title*='Enable Twilio']")
      end
    end
  end

  describe "send reminder", :js do
    it "as a supervisor opens the modal and sends the reminder" do
      organization = create(:casa_org)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
      supervisor = create(:supervisor, casa_org: organization)

      sign_in supervisor
      visit edit_volunteer_path(volunteer)

      expect(page).to have_button("Send reminder")
      click_on "Send reminder"
      expect(page).to have_text("Send CC to supervisor")
      click_on "Yes, send reminder"

      expect(page).to have_text("Reminder sent to volunteer")
    end

    it "as an admin offers the supervisor-and-admin CC option" do
      organization = create(:casa_org)
      admin = create(:casa_admin, casa_org_id: organization.id)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)

      sign_in admin
      visit edit_volunteer_path(volunteer)

      click_on "Send reminder"
      expect(page).to have_text("Send CC to supervisor and admin")
      click_on "Yes, send reminder"

      expect(page).to have_text("Reminder sent to volunteer")
    end
  end

  describe "impersonate button" do
    context "when user is an admin" do
      it "impersonates the volunteer" do
        organization = create(:casa_org)
        admin = create(:casa_admin, casa_org: organization)
        volunteer = create(:volunteer, casa_org: organization, display_name: "John Doe")
        sign_in admin
        visit edit_volunteer_path(volunteer)

        click_on "Impersonate"

        within(".header") do
          expect(page).to have_text(
            "You (#{admin.display_name}) are signed in as John Doe. " \
              "Click here to stop impersonating."
          )
        end
      end
    end

    context "when user is a supervisor" do
      it "impersonates the volunteer" do
        organization = create(:casa_org)
        supervisor = create(:supervisor, casa_org: organization, display_name: "Jane Smith")
        volunteer = create(:volunteer, casa_org: organization, display_name: "John Doe")
        sign_in supervisor
        visit edit_volunteer_path(volunteer)

        click_on "Impersonate"

        within(".header") do
          expect(page).to have_text(
            "You (#{supervisor.display_name}) are signed in as John Doe. " \
              "Click here to stop impersonating."
          )
        end
      end
    end

    context "when user is a volunteer" do
      it "does not show the impersonate button", :aggregate_failures do
        organization = create(:casa_org)
        volunteer = create(:volunteer, casa_org: organization)
        user = create(:volunteer, casa_org: organization)

        sign_in user
        visit edit_volunteer_path(volunteer)

        expect(page).to have_no_current_path(edit_volunteer_path(volunteer), ignore_query: true)

        expect(page).not_to have_link("Impersonate")
      end
    end
  end

  context "logged in as an admin" do
    it "can save notes about a volunteer" do
      organization = create(:casa_org)
      admin = create(:casa_admin, casa_org_id: organization.id)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)

      sign_in admin
      visit edit_volunteer_path(volunteer)

      freeze_time do
        current_date = Date.today
        fill_in("note[content]", with: "Great job today.")
        within(".notes") do
          click_on("Save note")
        end

        expect(page).to have_current_path(edit_volunteer_path(volunteer), ignore_query: true)
        within(".notes") do
          expect(page).to have_text("Great job today.")
          expect(page).to have_text(admin.display_name)
          expect(page).to have_text(I18n.l(current_date.to_date, format: :standard, default: ""))
        end
      end
    end

    it "can delete notes about a volunteer" do
      organization = create(:casa_org)
      admin = create(:casa_admin, casa_org_id: organization.id)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
      volunteer.notes.create(creator: admin, content: "Note_1")
      volunteer.notes.create(creator: admin, content: "Note_2")
      volunteer.notes.create(creator: admin, content: "Note_3")

      sign_in admin
      visit edit_volunteer_path(volunteer)

      expect(page).to have_css ".notes .table tbody tr", count: 3

      click_on("Delete", match: :first)

      expect(page).to have_css ".notes .table tbody tr", count: 2
    end

    it "shows an error and does not save a blank note" do
      organization = create(:casa_org)
      admin = create(:casa_admin, casa_org_id: organization.id)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)

      sign_in admin
      visit edit_volunteer_path(volunteer)

      within(".notes") do
        click_on("Save note")
      end

      expect(page).to have_current_path(edit_volunteer_path(volunteer), ignore_query: true)
      expect(page).to have_text("Content can't be blank")
      expect(volunteer.notes.reload).to be_empty
    end

    it "displays and allows deleting an existing blank note" do
      organization = create(:casa_org)
      admin = create(:casa_admin, casa_org_id: organization.id)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
      blank_note = volunteer.notes.build(creator: admin, content: "")
      blank_note.save!(validate: false)

      sign_in admin
      visit edit_volunteer_path(volunteer)

      expect(page).to have_css ".notes .table tbody tr", count: 1

      click_on("Delete", match: :first)

      expect(page).to have_no_css ".notes .table tbody tr"
      expect(Note.exists?(blank_note.id)).to be(false)
    end
  end

  context "logged in as a supervisor" do
    it "can save notes about a volunteer" do
      organization = create(:casa_org)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
      supervisor = volunteer.supervisor

      sign_in supervisor
      visit edit_volunteer_path(volunteer)

      freeze_time do
        current_date = Date.today
        fill_in("note[content]", with: "Great job today.")
        within(".notes") do
          click_on("Save note")
        end

        expect(page).to have_current_path(edit_volunteer_path(volunteer), ignore_query: true)
        within(".notes") do
          expect(page).to have_text("Great job today.")
          expect(page).to have_text(NamePresentation.strip_honorific(volunteer.supervisor.display_name))
          expect(page).to have_text(I18n.l(current_date.to_date, format: :standard, default: ""))
        end
      end
    end

    it "can delete notes about a volunteer" do
      organization = create(:casa_org)
      admin = create(:casa_admin, casa_org_id: organization.id)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)
      supervisor = volunteer.supervisor
      volunteer.notes.create(creator: admin, content: "Note_1")
      volunteer.notes.create(creator: admin, content: "Note_2")
      volunteer.notes.create(creator: admin, content: "Note_3")

      sign_in supervisor
      visit edit_volunteer_path(volunteer)

      expect(page).to have_css ".notes .table tbody tr", count: 3

      click_on("Delete", match: :first)

      expect(page).to have_css ".notes .table tbody tr", count: 2
    end
  end

  context "logged in as volunteer" do
    it "can't see the notes section" do
      organization = create(:casa_org)
      volunteer = create(:volunteer, :with_assigned_supervisor, casa_org: organization)
      sign_in volunteer
      visit edit_volunteer_path(volunteer)

      expect(page).to have_content("Sorry, you are not authorized to perform this action.")

      expect(page).not_to have_selector(".notes")
    end
  end

  describe "updating volunteer address" do
    context "with mileage reimbursement turned on" do
      it "shows 'Mailing address' label" do
        organization = create(:casa_org)
        admin = create(:casa_admin, casa_org_id: organization.id)
        volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)

        sign_in admin
        visit edit_volunteer_path(volunteer)

        expect(page).to have_text "Mailing address"
        expect(page).to have_selector "input[type=text][id=volunteer_address_attributes_line_1]"
      end

      it "updates successfully" do
        organization = create(:casa_org)
        admin = create(:casa_admin, casa_org_id: organization.id)
        volunteer = create(:volunteer, :with_assigned_supervisor, casa_org_id: organization.id)

        sign_in admin
        visit edit_volunteer_path(volunteer)

        fill_in "volunteer_address_attributes_line_1", with: "123 Main St"
        click_on "Submit"
        expect(page).to have_text "Volunteer was successfully updated."
        expect(page).to have_selector("input[value='123 Main St']")
      end
    end
  end
end
