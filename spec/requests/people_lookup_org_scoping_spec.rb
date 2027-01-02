# frozen_string_literal: true

require "rails_helper"

# People are looked up within the signed-in user's organization, so another org's ID behaves like a
# missing one instead of relying on the policy check that follows.
RSpec.describe "People lookups and organization scoping", type: :request do
  let(:organization) { create(:casa_org) }
  let(:other_organization) { create(:casa_org) }

  before { sign_in create(:casa_admin, casa_org: organization) }

  {
    volunteer: {
      patch: %i[activate_volunteer_path deactivate_volunteer_path reminder_volunteer_path volunteer_path],
      get: %i[edit_volunteer_path volunteer_path resend_invitation_volunteer_path
        send_reactivation_alert_volunteer_path impersonate_volunteer_path]
    },
    supervisor: {
      patch: %i[supervisor_path activate_supervisor_path deactivate_supervisor_path
        resend_invitation_supervisor_path change_to_admin_supervisor_path],
      get: %i[edit_supervisor_path]
    },
    casa_admin: {
      patch: %i[casa_admin_path activate_casa_admin_path deactivate_casa_admin_path
        resend_invitation_casa_admin_path change_to_supervisor_casa_admin_path],
      get: %i[edit_casa_admin_path]
    }
  }.each do |role, routes|
    describe role.to_s do
      let!(:own) { create(role, casa_org: organization) }
      let!(:foreign) { create(role, casa_org: other_organization) }

      it "can be edited in the user's own org" do
        get public_send(:"edit_#{role}_path", own)

        expect(response).to have_http_status(:ok)
      end

      routes.each do |verb, helpers|
        helpers.each do |helper|
          it "is not found in another org via #{verb.upcase} #{helper}", :aggregate_failures do
            expect {
              public_send(verb, public_send(helper, foreign), params: {role => {display_name: "Hijacked"}})
            }.not_to change { foreign.reload.attributes }
            expect(response).to have_http_status(:not_found)
          end
        end
      end
    end
  end

  describe "learning hours by volunteer" do
    it "shows a volunteer in the user's own org" do
      get learning_hours_volunteer_path(create(:volunteer, casa_org: organization))

      expect(response).to have_http_status(:ok)
    end

    it "is not found for a volunteer in another org" do
      get learning_hours_volunteer_path(create(:volunteer, casa_org: other_organization))

      expect(response).to have_http_status(:not_found)
    end
  end
end
