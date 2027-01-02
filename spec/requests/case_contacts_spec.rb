require "rails_helper"

RSpec.describe "/case_contacts", type: :request do
  let(:organization) { build(:casa_org) }
  let(:admin) { create(:casa_admin, casa_org: organization) }
  let(:volunteer) { create(:volunteer, casa_org: organization) }

  before { sign_in admin }

  describe "GET /index" do
    subject(:request) do
      get case_contacts_path(filterrific: filterrific, page: page)

      response
    end

    let!(:casa_case) { create(:casa_case, casa_org: organization) }
    let!(:past_contact) { create(:case_contact, casa_case: casa_case, occurred_at: 3.weeks.ago) }
    let!(:recent_contact) { create(:case_contact, casa_case: casa_case, occurred_at: 3.days.ago) }
    let(:filterrific) { {} }
    let(:page) { nil }

    it { is_expected.to have_http_status(:success) }

    it "returns all case contacts" do
      page = request.parsed_body.to_html
      expect(page).to include(past_contact.creator.display_name, recent_contact.creator.display_name)
    end

    context "with filters applied" do
      let(:filterrific) { {occurred_starting_at: 1.week.ago} }

      it "returns all case contacts" do
        page = request.parsed_body.to_html
        expect(page).to include(recent_contact.creator.display_name)
        expect(page).not_to include(past_contact.creator.display_name)
      end
    end

    context "when page exceeds the total number of pages" do
      let(:page) { 999 }

      it "renders the last page" do
        expect(request).to have_http_status(:success)
        html = request.parsed_body.to_html
        expect(html).to include(past_contact.creator.display_name, recent_contact.creator.display_name)
      end

      context "when a filter shortens the list" do
        let(:page) { 2 }
        let(:filterrific) { {occurred_starting_at: 1.week.ago} }

        before do
          create_list(:case_contact, Pagy::DEFAULT[:limit], casa_case: casa_case, creator: past_contact.creator, occurred_at: 3.weeks.ago)
        end

        it "renders the last page of the filtered results" do
          expect(request).to have_http_status(:success)
          html = request.parsed_body.to_html
          expect(html).to include(recent_contact.creator.display_name)
          expect(html).not_to include(past_contact.creator.display_name)
        end
      end

      context "when the list is empty" do
        let(:filterrific) { {occurred_starting_at: 1.day.from_now} }

        it "renders the empty state" do
          expect(request).to have_http_status(:success)
          expect(request.parsed_body.to_html).to include("No case contacts have been found.")
        end
      end
    end

    context "when logged in as a volunteer" do
      let(:assigned_case) { create(:casa_case, :with_one_case_assignment, casa_org: organization) }
      let(:unassigned_case) { casa_case }
      let(:volunteer) { assigned_case.assigned_volunteers.first }
      let!(:assigned_case_contact) { create(:case_contact, casa_case: assigned_case, creator: volunteer) }
      let!(:unassigned_case_contact) { create(:case_contact, casa_case: unassigned_case, creator: volunteer, duration_minutes: 180) }

      before { sign_in volunteer }

      it "returns only currently assigned cases" do
        page = request.parsed_body.to_html
        expect(page).to include("60 minutes")
        expect(page).not_to include("3 hours")
      end
    end
  end

  describe "GET /new" do
    subject(:request) do
      get new_case_contact_path

      response
    end

    it { is_expected.to have_http_status(:success) }

    # Opening the form used to INSERT a draft, so every abandoned click left an empty row behind.
    # It now renders an unsaved record; #create persists it at the first real save.
    it "renders the form without creating anything" do
      expect { request }.not_to change(CaseContact, :count)
      expect(response.body).to include("case-contact-form")
    end

    context "when current org has contact topics" do
      let(:contact_topics) do
        [build(:contact_topic, active: true, soft_delete: false)]
      end
      let(:organization) { create(:casa_org, contact_topics:) }

      it "does not create contact topic answers" do
        expect { request }
          .to not_change(CaseContact, :count)
          .and not_change(ContactTopicAnswer, :count)
      end
    end
  end

  describe "GET /edit" do
    subject(:request) do
      get edit_case_contact_url(case_contact)

      response
    end

    let(:case_contact) { create(:case_contact, casa_case: create(:casa_case, :with_case_assignments), notes: "Notes") }

    it { is_expected.to have_http_status(:redirect) }

    it "redirects to case contact form" do
      request
      expect(response).to redirect_to(case_contact_form_path(:details, case_contact_id: case_contact.id))
    end
  end

  describe "GET /drafts" do
    subject(:request) do
      get case_contacts_drafts_path

      response
    end

    it { is_expected.to have_http_status(:success) }

    context "when user is volunteer" do
      before { sign_in volunteer }

      # Volunteers now get their own drafts list (issue 7287), scoped to their own records.
      it { is_expected.to have_http_status(:success) }

      it "shows only the volunteer's own drafts" do
        casa_case = create(:casa_case, casa_org: organization)
        create(:case_contact, :started_status, creator: volunteer,
          draft_case_ids: [casa_case.id], notes: "MY DRAFT NOTE")
        create(:case_contact, :started_status, notes: "OTHER DRAFT NOTE")

        page = request.parsed_body.to_html

        expect(page).to include("MY DRAFT NOTE")
        expect(page).not_to include("OTHER DRAFT NOTE")
        expect(page).to include(casa_case.case_number)
      end
    end
  end

  describe "DELETE /destroy" do
    subject(:request) do
      delete case_contact_path(case_contact), headers: {HTTP_REFERER: case_contacts_path}

      response
    end

    let(:case_contact) { create(:case_contact) }

    it { is_expected.to redirect_to(case_contacts_path) }

    it "shows correct flash message" do
      request
      expect(flash[:notice]).to eq("Contact is successfully deleted.")
    end

    it "soft deletes the case_contact" do
      expect { request }.to change { case_contact.reload.deleted? }.from(false).to(true)
    end
  end

  describe "GET /restore" do
    subject(:request) do
      post restore_case_contact_path(case_contact), headers: {HTTP_REFERER: case_contacts_path}

      response
    end

    let(:case_contact) { create(:case_contact) }

    before { case_contact.destroy }

    it { is_expected.to redirect_to(case_contacts_path) }

    it "shows correct flash message" do
      request
      expect(flash[:notice]).to eq("Contact is successfully restored.")
    end

    it "soft deletes the case_contact" do
      expect { request }.to change { case_contact.reload.deleted? }.from(true).to(false)
    end
  end

  describe "GET /leave" do
    subject(:request) do
      get leave_case_contacts_form_path

      response
    end

    it "redirects back to referer or fallback location" do
      request
      expect(response).to redirect_to(case_contacts_path)
    end
  end
end
