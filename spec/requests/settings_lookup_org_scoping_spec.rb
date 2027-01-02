# frozen_string_literal: true

require "rails_helper"

# Settings records are looked up within the signed-in user's organization, so another org's ID behaves
# like a missing one instead of relying on the policy check that follows.
RSpec.describe "Settings record lookups and organization scoping", type: :request do
  let(:organization) { create(:casa_org) }
  let(:other_organization) { create(:casa_org) }

  context "when signed in as an admin" do
    before { sign_in create(:casa_admin, casa_org: organization) }

    {
      judge: :name,
      hearing_type: :name,
      language: :name,
      learning_hour_type: :name,
      learning_hour_topic: :name,
      contact_topic: :question,
      contact_type: :name
    }.each do |model, attribute|
      describe model.to_s do
        def record_for(model, org)
          return create(model, casa_org: org) unless model == :contact_type

          create(:contact_type, contact_type_group: create(:contact_type_group, casa_org: org))
        end

        it "can be edited in the user's own org" do
          get public_send(:"edit_#{model}_path", record_for(model, organization))

          expect(response).to have_http_status(:ok)
        end

        it "is not found in another org, and is left unchanged", :aggregate_failures do
          foreign = record_for(model, other_organization)

          get public_send(:"edit_#{model}_path", foreign)
          expect(response).to have_http_status(:not_found)

          expect {
            patch public_send(:"#{model}_path", foreign), params: {model => {attribute => "hijacked"}}
          }.not_to change { foreign.reload.attributes }
          expect(response).to have_http_status(:not_found)
        end
      end
    end

    it "does not soft delete another org's contact topic", :aggregate_failures do
      foreign = create(:contact_topic, casa_org: other_organization)

      expect { delete soft_delete_contact_topic_path(foreign) }.not_to change { foreign.reload.soft_delete }
      expect(response).to have_http_status(:not_found)
    end
  end

  context "when signed in as a volunteer" do
    let(:volunteer) { create(:volunteer, casa_org: organization) }

    before { sign_in volunteer }

    it "adds a language from their own org" do
      language = create(:language, casa_org: organization)

      patch add_language_users_path, params: {language_id: language.id}

      expect(volunteer.reload.languages).to contain_exactly(language)
    end

    it "does not add another org's language" do
      foreign = create(:language, casa_org: other_organization)

      patch add_language_users_path, params: {language_id: foreign.id}

      expect(volunteer.reload.languages).to be_empty
    end
  end
end
