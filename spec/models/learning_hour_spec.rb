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
    end

    describe ".all_volunteers_learning_hours" do
      subject(:all_volunteers_learning_hours) { described_class.all_volunteers_learning_hours(casa_admin.casa_org_id) }

      it "returns the total time spent for all volunteers" do
        expect(all_volunteers_learning_hours.length).to eq(2)
        expect(all_volunteers_learning_hours.last.total_time_spent).to eq(240)
      end
    end
  end

  describe "organization-aware date validation and normalization" do
    let(:org_time_zone) { "America/Los_Angeles" }
    let(:candidate_date) { nil }
    let(:casa_org) { create(:casa_org, time_zone: org_time_zone) }
    let(:user) { create(:user, casa_org: casa_org) }
    let(:learning_hour_type) { create(:learning_hour_type) }

    subject(:learning_hour) do
      build(:learning_hour, user: user, learning_hour_type: learning_hour_type, occurred_at: candidate_date, duration_hours: 1, duration_minutes: 0)
    end

    context "when organization is in America/Los_Angeles (UTC-8) in late evening" do
      let(:org_time_zone) { "America/Los_Angeles" }

      # Frozen local time: 2026-11-24 21:00:00 PST (next day 05:00:00 in UTC)
      around do |example|
        travel_to Time.find_zone("America/Los_Angeles").local(2026, 11, 24, 21, 0, 0) do
          example.run
        end
      end

      context "with today's local date (2026-11-24)" do
        let(:candidate_date) { Date.new(2026, 11, 24) }

        it { is_expected.to be_valid }
      end

      context "with tomorrow's local date (2026-11-25)" do
        let(:candidate_date) { Date.new(2026, 11, 25) }

        it "is invalid and attaches error to :date with preserved message" do
          expect(learning_hour).not_to be_valid
          expect(learning_hour.errors[:date]).to eq(["cannot be in the future"])
          expect(learning_hour.errors.full_messages).to include("Date cannot be in the future")
        end
      end
    end

    context "when organization is in Asia/Kolkata (UTC+5:30) in early morning" do
      let(:org_time_zone) { "Asia/Kolkata" }

      # Frozen local time: 2026-11-25 02:30:00 IST (previous day 21:00:00 in UTC)
      around do |example|
        travel_to Time.find_zone("Asia/Kolkata").local(2026, 11, 25, 2, 30, 0) do
          example.run
        end
      end

      it "accepts today's local date (2026-11-25)" do
        learning_hour.occurred_at = Date.new(2026, 11, 25)
        expect(learning_hour).to be_valid
      end

      it "rejects tomorrow's local date (2026-11-26)" do
        learning_hour.occurred_at = Date.new(2026, 11, 26)
        expect(learning_hour).not_to be_valid
        expect(learning_hour.errors[:date]).to eq(["cannot be in the future"])
      end
    end

    context "when organization is in Asia/Tokyo (UTC+9) in early morning" do
      let(:org_time_zone) { "Asia/Tokyo" }

      # Frozen local time: 2026-11-25 01:00:00 JST (previous day 16:00:00 in UTC)
      around do |example|
        travel_to Time.find_zone("Asia/Tokyo").local(2026, 11, 25, 1, 0, 0) do
          example.run
        end
      end

      context "with today's local date (2026-11-25)" do
        let(:candidate_date) { Date.new(2026, 11, 25) }

        it "is valid, fixing the positive UTC offset bug" do
          expect(learning_hour).to be_valid
        end
      end

      context "with tomorrow's local date (2026-11-26)" do
        let(:candidate_date) { Date.new(2026, 11, 26) }

        it "is invalid" do
          expect(learning_hour).not_to be_valid
          expect(learning_hour.errors[:date]).to eq(["cannot be in the future"])
        end
      end
    end

    context "when multiple organizations are evaluated at the exact same frozen UTC instant" do
      # Frozen instant: 2026-11-24 20:00:00 UTC
      # Tokyo (UTC+9): 2026-11-25 05:00:00 JST (today: 2026-11-25)
      # LA (UTC-8):    2026-11-24 12:00:00 PST (today: 2026-11-24)
      around do |example|
        travel_to Time.utc(2026, 11, 24, 20, 0, 0) do
          example.run
        end
      end

      let(:org_tokyo) { create(:casa_org, time_zone: "Asia/Tokyo") }
      let(:org_la) { create(:casa_org, time_zone: "America/Los_Angeles") }
      let(:user_tokyo) { create(:user, casa_org: org_tokyo) }
      let(:user_la) { create(:user, casa_org: org_la) }
      let(:candidate_date) { Date.new(2026, 11, 25) }

      it "accepts 2026-11-25 for Tokyo (today) and rejects it for LA (tomorrow)" do
        lh_tokyo = build(:learning_hour, user: user_tokyo, learning_hour_type: learning_hour_type, occurred_at: candidate_date, duration_hours: 1, duration_minutes: 0)
        lh_la = build(:learning_hour, user: user_la, learning_hour_type: learning_hour_type, occurred_at: candidate_date, duration_hours: 1, duration_minutes: 0)

        expect(lh_tokyo).to be_valid
        expect(lh_la).not_to be_valid
        expect(lh_la.errors[:date]).to eq(["cannot be in the future"])
      end
    end

    context "when caller is in an explicit UTC context outside a request" do
      around do |example|
        Time.use_zone("UTC") do
          travel_to Time.utc(2026, 11, 24, 12, 0, 0) do
            example.run
          end
        end
      end

      it "evaluates against the organization association timezone when present" do
        lh = build(:learning_hour, user: user, learning_hour_type: learning_hour_type, occurred_at: "2026-11-24", duration_hours: 1, duration_minutes: 0)
        expect(lh).to be_valid
      end

      it "respects explicit UTC context when user association is missing" do
        lh = build(:learning_hour, user: nil, learning_hour_type: learning_hour_type, occurred_at: Date.new(2026, 11, 24), duration_hours: 1, duration_minutes: 0)
        lh.valid?
        expect(lh.errors[:date]).to be_empty

        lh.occurred_at = Date.new(2026, 11, 25)
        lh.valid?
        expect(lh.errors[:date]).to eq(["cannot be in the future"])
      end
    end

    context "when user association is missing" do
      subject(:unassociated_hour) do
        build(:learning_hour, user: nil, learning_hour_type: learning_hour_type, occurred_at: Date.current, duration_hours: 1, duration_minutes: 0)
      end

      it "safely falls back without raising NoMethodError" do
        expect { unassociated_hour.valid? }.not_to raise_error
      end
    end

    context "when organization has nil or invalid timezone" do
      let(:casa_org) { build_stubbed(:casa_org, time_zone: nil) }
      let(:user) { build_stubbed(:user, casa_org: casa_org) }

      it "falls back to America/New_York via time_zone_object" do
        expect(learning_hour.organization_time_zone.name).to eq("America/New_York")
      end
    end

    describe "date-only assignment, persistence, and reload behavior" do
      let(:org_time_zone) { "America/Los_Angeles" }

      around do |example|
        Time.use_zone("UTC") do
          travel_to Time.utc(2026, 11, 24, 14, 0, 0) do
            example.run
          end
        end
      end

      it "normalizes date-only values to organization midnight and prevents reload drift" do
        lh = create(:learning_hour, user: user, learning_hour_type: learning_hour_type, occurred_at: "2026-11-20", duration_hours: 1, duration_minutes: 0)
        reloaded = LearningHour.find(lh.id)

        expect(reloaded.occurred_at.in_time_zone(casa_org.time_zone_object).to_date).to eq(Date.new(2026, 11, 20))
        expect(reloaded.occurred_at.in_time_zone(casa_org.time_zone_object).hour).to eq(0)
        expect(reloaded.occurred_at.in_time_zone(casa_org.time_zone_object).min).to eq(0)
      end

      it "preserves non-midnight timestamps untouched" do
        timestamp = Time.utc(2026, 11, 20, 14, 30, 45)
        lh = create(:learning_hour, user: user, learning_hour_type: learning_hour_type, occurred_at: timestamp, duration_hours: 1, duration_minutes: 0)
        reloaded = LearningHour.find(lh.id)

        expect(reloaded.occurred_at).to eq(timestamp)
      end

      it "preserves midnight timestamps with non-zero nanoseconds untouched" do
        timestamp_with_nsec = Time.utc(2026, 11, 20, 0, 0, 0, 500)
        lh = build(:learning_hour, user: user, learning_hour_type: learning_hour_type, occurred_at: timestamp_with_nsec, duration_hours: 1, duration_minutes: 0)
        lh.valid?

        expect(lh.occurred_at.nsec).to be > 0
      end
    end
  end
end
