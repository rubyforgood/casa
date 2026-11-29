require "rails_helper"

RSpec.describe LearningHour, type: :model do
  it "has a title" do
    learning_hour = build_stubbed(:learning_hour, name: nil)
    expect(learning_hour).not_to be_valid
    expect(learning_hour.errors[:name]).to eq(["/ Title cannot be blank"])
  end

  it "has a learning_hour_type" do
    learning_hour = build_stubbed(:learning_hour, learning_hour_type: nil)
    expect(learning_hour).not_to be_valid
    expect(learning_hour.errors[:learning_hour_type]).to eq(["must exist"])
  end

  context "duration_hours is zero" do
    it "has a duration in minutes that is greater than 0" do
      learning_hour = build_stubbed(:learning_hour, duration_hours: 0, duration_minutes: 0)
      expect(learning_hour).not_to be_valid
      expect(learning_hour.errors[:duration_minutes]).to eq(["and hours (total duration) must be greater than 0"])
    end
  end

  context "duration_hours is greater than zero" do
    it "has a duration in minutes that is greater than 0" do
      learning_hour = build_stubbed(:learning_hour, duration_hours: 1, duration_minutes: 0)
      expect(learning_hour).to be_valid
      expect(learning_hour.errors[:duration_minutes]).to eq([])
    end
  end

  it "has an occurred_at date" do
    learning_hour = build_stubbed(:learning_hour, occurred_at: nil)
    expect(learning_hour).not_to be_valid
    expect(learning_hour.errors[:occurred_at]).to eq(["can't be blank"])
  end

  it "has date that is not in the future" do
    learning_hour = build_stubbed(:learning_hour, occurred_at: 1.day.from_now)
    expect(learning_hour).not_to be_valid
  end

  it "Date cannot be before 01-01-1989" do
    learning_hour = build_stubbed(:learning_hour, occurred_at: "1984-01-01".to_date)
    expect(learning_hour).not_to be_valid
    expect(learning_hour.errors[:occurred_at]).to eq(["is not valid: Occurred on Date cannot be prior to 1/1/1989."])
  end

  it "does not require learning_hour_topic if casa_org learning_hour_topic disabled" do
    learning_hour = build_stubbed(:learning_hour, learning_hour_topic: nil)
    expect(learning_hour).to be_valid
  end

  it "requires learning_hour_topic if casa_org learning_hour_topic enabled" do
    casa_org = build(:casa_org, learning_topic_active: true)
    user = build(:user, casa_org: casa_org)
    learning_hour = build(:learning_hour, user: user)
    expect(learning_hour).not_to be_valid
    expect(learning_hour.errors[:learning_hour_topic]).to eq(["can't be blank"])
  end

  describe "scopes" do
    let(:casa_org_1) { build(:casa_org) }
    let!(:learning_hours) do
      [
        create(:learning_hour, user: volunteer1, duration_hours: 1, duration_minutes: 0),
        create(:learning_hour, user: volunteer1, duration_hours: 2, duration_minutes: 0),
        create(:learning_hour, user: volunteer2, duration_hours: 1, duration_minutes: 0),
        create(:learning_hour, user: volunteer2, duration_hours: 3, duration_minutes: 0),
        create(:learning_hour, user: volunteer3, duration_hours: 1, duration_minutes: 0)
      ]
    end
    let(:casa_org_2) { build(:casa_org) }

    let(:casa_admin) { create(:casa_admin, display_name: "Supervisor", casa_org: casa_org_1) }
    let(:supervisor) { create(:supervisor, display_name: "Supervisor", casa_org: casa_org_1) }
    let(:volunteer1) { create(:volunteer, display_name: "Volunteer 1", casa_org: casa_org_1) }
    let(:volunteer2) { create(:volunteer, display_name: "Volunteer 2", casa_org: casa_org_1) }
    let(:volunteer3) { create(:volunteer, display_name: "Volunteer 3", casa_org: casa_org_2) }

    before do
      supervisor.volunteers << volunteer1
    end

    describe ".supervisor_volunteers_learning_hours" do
      subject(:supervisor_volunteers_learning_hours) { described_class.supervisor_volunteers_learning_hours(supervisor.id) }

      context "with specified supervisor" do
        it "returns the total time spent for supervisor's volunteers" do
          expect(supervisor_volunteers_learning_hours.length).to eq(1)
          expect(supervisor_volunteers_learning_hours.first.total_time_spent).to eq(180)
        end
      end

      context "with a date range" do
        let(:range) { Date.current.beginning_of_year..Date.current }

        before do
          create(:learning_hour, user: volunteer1, duration_hours: 4, duration_minutes: 0, occurred_at: 2.years.ago)
          late_today = create(:learning_hour, user: volunteer1, duration_hours: 0, duration_minutes: 30, occurred_at: Date.current)
          late_today.update_columns(occurred_at: Date.current.end_of_day - 1.minute)
        end

        it "includes entries through the end of the final day and excludes older entries" do
          rows = described_class.supervisor_volunteers_learning_hours(supervisor.id, range)

          expect(rows.length).to eq(1)
          expect(rows.first.user_id).to eq(volunteer1.id)
          expect(rows.first.display_name).to eq("Volunteer 1")
          expect(rows.first.total_time_spent).to eq(210)
        end
      end
    end

    describe ".all_volunteers_learning_hours" do
      subject(:all_volunteers_learning_hours) { described_class.all_volunteers_learning_hours(casa_admin.casa_org_id) }

      it "returns the total time spent for all volunteers in the org ordered by display name" do
        expect(all_volunteers_learning_hours.length).to eq(2)
        expect(all_volunteers_learning_hours.map(&:user_id)).to eq([volunteer1.id, volunteer2.id])
        expect(all_volunteers_learning_hours.last.total_time_spent).to eq(240)
      end

      it "excludes volunteers from other organizations" do
        expect(all_volunteers_learning_hours.map(&:user_id)).not_to include(volunteer3.id)
      end

      context "with a date range" do
        let(:range) { Date.current.beginning_of_year..Date.current }

        before do
          create(:learning_hour, user: volunteer1, duration_hours: 5, duration_minutes: 0, occurred_at: Date.current.beginning_of_year - 1.day)
        end

        it "only totals learning hours occurring within the range" do
          rows = described_class.all_volunteers_learning_hours(casa_admin.casa_org_id, range)

          expect(rows.first.total_time_spent).to eq(180)
          expect(rows.last.total_time_spent).to eq(240)
        end
      end
    end
  end
end
