# frozen_string_literal: true

require "rails_helper"

# Activity records are looked up within the signed-in user's organization (notifications within the
# signed-in user), so another org's ID behaves like a missing one.
RSpec.describe "Activity record lookups and organization scoping", type: :request do
  let(:organization) { create(:casa_org, other_duties_enabled: true) }
  let(:other_organization) { create(:casa_org) }
  let(:volunteer) { create(:volunteer, casa_org: organization) }
  let(:foreign_volunteer) { create(:volunteer, casa_org: other_organization) }
  let(:admin) { create(:casa_admin, casa_org: organization) }
  let(:foreign_case) { create(:casa_case, casa_org: other_organization) }
  let(:foreign_contact) { create(:case_contact, casa_case: foreign_case, creator: foreign_volunteer) }

  describe "learning hours" do
    before { sign_in volunteer }

    it "redirects for another org's entry, as for a missing one", :aggregate_failures do
      foreign = create(:learning_hour, user: foreign_volunteer)

      expect { delete learning_hour_path(foreign) }.not_to change(LearningHour, :count)
      expect(response).to redirect_to(learning_hours_path)
    end
  end

  describe "other duties" do
    before { sign_in volunteer }

    it "is not found in another org", :aggregate_failures do
      foreign = create(:other_duty, creator: foreign_volunteer)

      get edit_other_duty_path(foreign)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "additional expenses" do
    before { sign_in admin }

    it "is not found in another org", :aggregate_failures do
      foreign = create(:additional_expense, case_contact: foreign_contact)

      expect { delete additional_expense_path(foreign), as: :json }.not_to change(AdditionalExpense, :count)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "contact topic answers" do
    before { sign_in admin }

    it "is not found in another org", :aggregate_failures do
      foreign = create(:contact_topic_answer, case_contact: foreign_contact)

      expect { delete contact_topic_answer_path(foreign), as: :json }.not_to change(ContactTopicAnswer, :count)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "case contact form" do
    before { sign_in admin }

    it "is not found in another org", :aggregate_failures do
      get case_contact_form_path(:details, case_contact_id: foreign_contact.id)
      expect(response).to have_http_status(:not_found)

      expect {
        patch case_contact_form_path(:details, case_contact_id: foreign_contact.id),
          params: {case_contact: {notes: "hijacked"}}
      }.not_to change { foreign_contact.reload.attributes }
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "notifications" do
    before { sign_in volunteer }

    it "is not found for another user's notification", :aggregate_failures do
      notification = create(:notification, :followup_with_note, recipient: foreign_volunteer)

      post mark_as_read_notification_path(notification)

      expect(response).to have_http_status(:not_found)
      expect(notification.reload.read_at).to be_nil
    end
  end
end
