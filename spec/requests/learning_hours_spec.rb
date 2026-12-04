require "rails_helper"

RSpec.describe "LearningHours", type: :request do
  let(:volunteer) { create(:volunteer) }

  shared_examples "test request with user" do |factory|
    let(:user) { create(factory) }

    before { sign_in user }

    describe "GET /index" do
      it "succeeds" do
        get learning_hours_path
        expect(response).to have_http_status(:success)
      end

      it "displays the time completed column, naming the period it covers" do
        get learning_hours_path

        expect(response.body).to include("Time completed")
        # The header states the period rather than claiming "this year" -- nothing filtered
        # occurred_at, so that total was actually all-time.
        expect(response.body).to include("since #{I18n.l(Date.current.beginning_of_year, format: :full)}")
      end
    end
  end

  context "as a volunteer user" do
    before { sign_in volunteer }

    describe "GET /index" do
      it "succeeds" do
        get learning_hours_path
        expect(response).to have_http_status(:success)
      end

      it "displays the Learning topic column if learning_topic_active is true" do
        volunteer.casa_org.update(learning_topic_active: true)
        get learning_hours_path
        expect(response.body).to include("Learning topic")
      end

      it "does not display the Learning topic column if learning_topic_active is false" do
        volunteer.casa_org.update(learning_topic_active: false)
        get learning_hours_path
        expect(response.body).not_to include("Learning topic")
      end
    end

    describe "GET /new and GET /edit" do
      it "defaults occurred_at to organization-local Date.current around UTC midnight" do
        volunteer.casa_org.update!(time_zone: "America/Los_Angeles")
        travel_to Time.utc(2026, 11, 25, 2, 0, 0) do # 2026-11-24 18:00 PST
          get new_learning_hour_path

          expect(response).to have_http_status(:success)
          expect(response.body).to include('value="2026-11-24"')
        end
      end

      it "preserves an already assigned occurred_at value on edit" do
        learning_hour = create(:learning_hour, user: volunteer, occurred_at: Date.new(2026, 11, 10))
        get edit_learning_hour_path(learning_hour)

        expect(response).to have_http_status(:success)
        expect(response.body).to include('value="2026-11-10"')
      end
    end
  end

  context "as a supervisor user" do
    include_examples "test request with user", :supervisor
  end

  context "as an admin user" do
    include_examples "test request with user", :casa_admin
  end
end
