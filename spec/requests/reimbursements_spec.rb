require "rails_helper"

RSpec.describe ReimbursementsController, type: :request do
  let(:admin) { create(:casa_admin) }
  let(:case_contact) { create(:case_contact) }

  before do
    sign_in(admin)
  end

  describe "GET /index" do
    it "calls ReimbursementPolicy::Scope to filter reimbursements" do
      contact_relation = double(CaseContact)
      allow(contact_relation).to receive_message_chain(
        :want_driving_reimbursement,
        :created_max_ago,
        :filter_by_reimbursement_status
      ).and_return(CaseContact.none)
      allow(ReimbursementPolicy::Scope).to receive(:new)
        .with(admin, CaseContact.joins(:casa_case))
        .and_return(double(resolve: contact_relation))

      expect(contact_relation).to receive_message_chain(
        :want_driving_reimbursement,
        :created_max_ago,
        :filter_by_reimbursement_status
      )

      get reimbursements_url

      expect(ReimbursementPolicy::Scope).to have_received(:new)
        .with(admin, CaseContact.joins(:casa_case))
    end

    context "with occurred_at date filters in non-UTC organizations" do
      let(:kolkata_org) { create(:casa_org, time_zone: "Asia/Kolkata") }
      let(:kolkata_admin) { create(:casa_admin, casa_org: kolkata_org) }
      let(:kolkata_case) { create(:casa_case, casa_org: kolkata_org) }
      let(:kolkata_volunteer) { create(:volunteer, casa_org: kolkata_org) }
      let(:kolkata_zone) { ActiveSupport::TimeZone["Asia/Kolkata"] }

      let!(:before_start) do
        create(:case_contact,
          casa_case: kolkata_case,
          creator: kolkata_volunteer,
          want_driving_reimbursement: true,
          miles_driven: 10,
          occurred_at: kolkata_zone.local(2026, 11, 19, 23, 59, 59))
      end
      let!(:start_midnight) do
        create(:case_contact,
          casa_case: kolkata_case,
          creator: kolkata_volunteer,
          want_driving_reimbursement: true,
          miles_driven: 12,
          occurred_at: kolkata_zone.local(2026, 11, 20, 0, 0, 0))
      end
      let!(:end_of_day) do
        create(:case_contact,
          casa_case: kolkata_case,
          creator: kolkata_volunteer,
          want_driving_reimbursement: true,
          miles_driven: 15,
          occurred_at: kolkata_zone.local(2026, 11, 21, 23, 59, 59))
      end
      let!(:after_end) do
        create(:case_contact,
          casa_case: kolkata_case,
          creator: kolkata_volunteer,
          want_driving_reimbursement: true,
          miles_driven: 18,
          occurred_at: kolkata_zone.local(2026, 11, 22, 0, 0, 0))
      end

      before { sign_in(kolkata_admin) }

      it "filters using organization-local beginning_of_day and end_of_day" do
        get reimbursements_url, params: {occurred_at: {start: "2026-11-20", end: "2026-11-21"}}

        expect(response).to have_http_status(:ok)
        expect(assigns(:reimbursements)).to contain_exactly(start_midnight, end_of_day)
      end

      it "handles blank and missing start/end parameters safely" do
        get reimbursements_url, params: {occurred_at: {start: ""}}

        expect(response).to have_http_status(:ok)
        expect(assigns(:reimbursements)).to contain_exactly(before_start, start_midnight, end_of_day, after_end)
      end
    end

    context "with occurred_at date filters in negative-offset organization (America/Los_Angeles)" do
      let(:la_org) { create(:casa_org, time_zone: "America/Los_Angeles") }
      let(:la_admin) { create(:casa_admin, casa_org: la_org) }
      let(:la_case) { create(:casa_case, casa_org: la_org) }
      let(:la_volunteer) { create(:volunteer, casa_org: la_org) }
      let(:la_zone) { ActiveSupport::TimeZone["America/Los_Angeles"] }

      let!(:evening_on_end_date) do
        create(:case_contact,
          casa_case: la_case,
          creator: la_volunteer,
          want_driving_reimbursement: true,
          miles_driven: 10,
          occurred_at: la_zone.local(2026, 11, 20, 18, 0, 0))
      end
      let!(:next_day_midnight) do
        create(:case_contact,
          casa_case: la_case,
          creator: la_volunteer,
          want_driving_reimbursement: true,
          miles_driven: 20,
          occurred_at: la_zone.local(2026, 11, 21, 0, 0, 0))
      end

      before { sign_in(la_admin) }

      it "includes evening contacts on the selected local end date" do
        get reimbursements_url, params: {occurred_at: {start: "2026-11-20", end: "2026-11-20"}}

        expect(response).to have_http_status(:ok)
        expect(assigns(:reimbursements)).to contain_exactly(evening_on_end_date)
      end
    end
  end

  describe "PATCH /mark_as_complete" do
    it "changes reimbursement status to complete" do
      patch reimbursement_mark_as_complete_url(case_contact, case_contact: {reimbursement_complete: true})

      expect(response).to redirect_to(reimbursements_path)
      expect(response).to have_http_status(:redirect)
      expect(case_contact.reload.reimbursement_complete).to be_truthy
    end

    context "when the signed-in user is a supervisor" do
      let(:supervisor) { create(:supervisor) }

      before { sign_in(supervisor) }

      it "redirects away without changing the reimbursement status" do
        patch reimbursement_mark_as_complete_url(case_contact, case_contact: {reimbursement_complete: true})

        expect(response).to redirect_to(root_url)
        expect(response).to have_http_status(:redirect)
        expect(case_contact.reload.reimbursement_complete).to be_falsey
      end
    end

    it "sends a notification to the case_contact's creator" do
      expect do
        patch reimbursement_mark_as_complete_url(case_contact, case_contact: {reimbursement_complete: true})
      end.to change(Noticed::Notification, :count).by(1)

      notification = Noticed::Notification.last
      expect(notification.recipient).to eq(case_contact.creator)
    end

    context "when the case contact has a supervisor" do
      it "sends a notification to the case_contact's creator and supervisor" do
        supervisor = build(:supervisor)
        volunteer = build(:volunteer, supervisor:)
        case_contact = create(:case_contact, creator: volunteer)

        expect do
          patch reimbursement_mark_as_complete_url(case_contact, case_contact: {reimbursement_complete: true})
        end.to change(Noticed::Notification, :count).by(2)

        expect(Noticed::Notification.first.recipient).to eq(case_contact.creator)
        expect(Noticed::Notification.last.recipient).to eq(case_contact.supervisor)
      end
    end

    context "when reimbursement_complete arrives as the string \"1\" instead of a boolean" do
      # Default Rails checkboxes submit "1"/"0"; the boolean cast must handle this too.
      it "still sends a notification" do
        expect do
          patch reimbursement_mark_as_complete_url(case_contact, case_contact: {reimbursement_complete: "1"})
        end.to change(Noticed::Notification, :count).by(1)
      end
    end
  end

  describe "PATCH /mark_as_needs_review" do
    before { case_contact.update(reimbursement_complete: true) }

    it "changes reimbursement status to needs review" do
      patch reimbursement_mark_as_needs_review_url(case_contact, case_contact: {reimbursement_complete: false})
      expect(response).to redirect_to(reimbursements_path)
      expect(response).to have_http_status(:redirect)
      expect(case_contact.reload.reimbursement_complete).to be_falsey
    end

    it "does not send a notification" do
      expect do
        patch reimbursement_mark_as_needs_review_url(case_contact, case_contact: {reimbursement_complete: false})
      end.not_to change(Noticed::Notification, :count)
    end

    context "when reimbursement_complete arrives as the string \"0\" instead of a boolean" do
      # Mirror of the "1" case: "0" must cast to false, not a truthy string.
      it "still withholds the notification" do
        expect do
          patch reimbursement_mark_as_needs_review_url(case_contact, case_contact: {reimbursement_complete: "0"})
        end.not_to change(Noticed::Notification, :count)
      end
    end
  end
end
