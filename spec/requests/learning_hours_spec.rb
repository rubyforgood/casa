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
  end

  context "as a supervisor user" do
    include_examples "test request with user", :supervisor

    describe "GET /index" do
      let(:org_a) { create(:casa_org) }
      let(:org_b) { create(:casa_org) }
      let(:supervisor_a) { create(:supervisor, casa_org: org_a) }
      let(:assigned_volunteer) { create(:volunteer, casa_org: org_a, supervisor: supervisor_a, display_name: "Assigned Volunteer") }
      let(:unassigned_volunteer) { create(:volunteer, casa_org: org_a, display_name: "Unassigned Volunteer") }
      let(:other_org_volunteer) { create(:volunteer, casa_org: org_b, display_name: "Other Org Sup Volunteer") }

      before do
        create(:learning_hour, user: assigned_volunteer, duration_hours: 2, duration_minutes: 15, occurred_at: Date.current)
        create(:learning_hour, user: unassigned_volunteer, duration_hours: 4, duration_minutes: 0, occurred_at: Date.current)
        create(:learning_hour, user: other_org_volunteer, duration_hours: 5, duration_minutes: 0, occurred_at: Date.current)
        sign_in supervisor_a
      end

      it "only shows volunteers assigned to the supervisor in their organization" do
        get learning_hours_path

        expect(response).to have_http_status(:success)
        expect(response.body).to include("Assigned Volunteer")
        expect(response.body).to include("2 hours 15 minutes")
        expect(response.body).not_to include("Unassigned Volunteer")
        expect(response.body).not_to include("Other Org Sup Volunteer")
      end
    end
  end

  context "as an admin user" do
    include_examples "test request with user", :casa_admin

    describe "GET /index cross-org isolation, caching, and pagination" do
      let(:org_a) { create(:casa_org) }
      let(:org_b) { create(:casa_org) }
      let(:admin_a) { create(:casa_admin, casa_org: org_a) }
      let(:admin_b) { create(:casa_admin, casa_org: org_b) }
      let(:volunteer_b) { create(:volunteer, casa_org: org_b, display_name: "Org B Volunteer") }

      it "does not leak volunteers from another organization even when caching is active" do
        memory_cache = ActiveSupport::Cache::MemoryStore.new
        allow(Rails).to receive(:cache).and_return(memory_cache)

        volunteer_a = create(:volunteer, casa_org: org_a, display_name: "Org A Volunteer")
        create(:learning_hour, user: volunteer_a, duration_hours: 2, duration_minutes: 0, occurred_at: Date.current)
        create(:learning_hour, user: volunteer_b, duration_hours: 3, duration_minutes: 0, occurred_at: Date.current)

        sign_in admin_b
        get learning_hours_path
        expect(response.body).to include("Org B Volunteer")
        expect(response.body).not_to include("Org A Volunteer")

        sign_out admin_b
        sign_in admin_a
        get learning_hours_path
        expect(response.body).to include("Org A Volunteer")
        expect(response.body).not_to include("Org B Volunteer")
      end

      it "paginates cached roster totals without re-running the aggregate query" do
        memory_cache = ActiveSupport::Cache::MemoryStore.new
        allow(Rails).to receive(:cache).and_return(memory_cache)

        learning_hour_type = create(:learning_hour_type, casa_org: org_a)
        volunteers = 26.times.map do |i|
          vol = create(:volunteer, casa_org: org_a, display_name: format("Volunteer %02d", i + 1))
          create(:learning_hour, user: vol, learning_hour_type: learning_hour_type, duration_hours: 1, duration_minutes: 0, occurred_at: Date.current)
          vol
        end

        sign_in admin_a
        get learning_hours_path
        expect(response).to have_http_status(:success)
        page_one_body = Nokogiri::HTML(response.body).at_css("tbody").text
        expect(page_one_body).to include(volunteers.first.display_name)
        expect(page_one_body).not_to include(volunteers.last.display_name)

        aggregate_queries = 0
        subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
          aggregate_queries += 1 if payload[:sql].include?("SUM(learning_hours.duration_minutes")
        end

        get learning_hours_path(page: 2)
        expect(response).to have_http_status(:success)
        page_two_body = Nokogiri::HTML(response.body).at_css("tbody").text
        expect(page_two_body).to include(volunteers.last.display_name)
        expect(page_two_body).not_to include(volunteers.first.display_name)
        expect(aggregate_queries).to eq(0)
      ensure
        ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
      end
    end
  end
end
