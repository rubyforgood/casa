require "rails_helper"

RSpec.describe CasaCase, type: :model do
  subject { build(:casa_case) }

  it { is_expected.to have_many(:case_assignments).dependent(:destroy) }
  it { is_expected.to belong_to(:casa_org) }
  it { is_expected.to have_many(:casa_case_emancipation_categories).dependent(:destroy) }
  it { is_expected.to have_many(:emancipation_categories).through(:casa_case_emancipation_categories) }
  it { is_expected.to have_many(:casa_case_emancipation_options).dependent(:destroy) }
  it { is_expected.to have_many(:emancipation_options).through(:casa_case_emancipation_options) }
  it { is_expected.to have_many(:case_court_orders).dependent(:destroy) }
  it { is_expected.to have_many(:volunteers).through(:case_assignments) }

  describe "validations" do
    describe "case_number" do
      it { is_expected.to validate_presence_of(:case_number) }
      it { is_expected.to validate_uniqueness_of(:case_number).scoped_to(:casa_org_id).case_insensitive }
    end

    describe "date_in_care" do
      it "is valid when blank" do
        casa_case = CasaCase.new(date_in_care: nil)
        casa_case.valid?
        expect(casa_case.errors[:date_in_care]).to eq([])
      end

      it "is not valid before 1989" do
        casa_case = CasaCase.new(date_in_care: "1984-01-01".to_date)
        expect(casa_case.valid?).to be false
        expect(casa_case.errors[:date_in_care]).to eq(["is not valid: Youth's Date in Care cannot be prior to 1/1/1989."])
      end

      it "is not valid with a future date" do
        casa_case = CasaCase.new(date_in_care: 1.day.from_now)
        expect(casa_case.valid?).to be false
        expect(casa_case.errors[:date_in_care]).to eq(["is not valid: Youth's Date in Care cannot be a future date."])
      end

      it "is valid today" do
        casa_case = CasaCase.new(date_in_care: Time.current)
        casa_case.valid?
        expect(casa_case.errors[:date_in_care]).to eq([])
      end

      it "is valid in the past after 1989" do
        casa_case = CasaCase.new(date_in_care: "1997-08-29".to_date)
        casa_case.valid?
        expect(casa_case.errors[:date_in_care]).to eq([])
      end
    end

    describe "birth_month_year_youth" do
      it { is_expected.to validate_presence_of(:birth_month_year_youth) }

      it "is not valid before 1989" do
        casa_case = CasaCase.new(birth_month_year_youth: "1984-01-01".to_date)
        expect(casa_case.valid?).to be false
        expect(casa_case.errors[:birth_month_year_youth]).to eq(["is not valid: Youth's Birth Month & Year cannot be prior to 1/1/1989."])
      end

      it "is not valid with a future date" do
        casa_case = CasaCase.new(birth_month_year_youth: 1.day.from_now)
        expect(casa_case.valid?).to be false
        expect(casa_case.errors[:birth_month_year_youth]).to eq(["is not valid: Youth's Birth Month & Year cannot be a future date."])
      end

      it "is valid today" do
        casa_case = CasaCase.new(birth_month_year_youth: Time.current)
        casa_case.valid?
        expect(casa_case.errors[:birth_month_year_youth]).to eq([])
      end

      it "is valid in the past after 1989" do
        casa_case = CasaCase.new(birth_month_year_youth: "1997-08-29".to_date)
        casa_case.valid?
        expect(casa_case.errors[:birth_month_year_youth]).to eq([])
      end
    end

    describe "organization-local future-date boundaries" do
      it "rejects UTC-today when it is tomorrow in America/Los_Angeles" do
        la_org = build(:casa_org, time_zone: "America/Los_Angeles")
        la_zone = ActiveSupport::TimeZone["America/Los_Angeles"]
        travel_to Time.utc(2026, 11, 25, 2, 0, 0) do # 2026-11-24 18:00 PST
          casa_case = CasaCase.new(
            casa_org: la_org,
            case_number: "CINA-LA-1",
            birth_month_year_youth: la_zone.local(2026, 11, 25, 0, 0, 0),
            date_in_care: la_zone.local(2026, 11, 25, 0, 0, 0)
          )
          expect(casa_case).not_to be_valid
          expect(casa_case.errors[:birth_month_year_youth]).to include("is not valid: Youth's Birth Month & Year cannot be a future date.")
          expect(casa_case.errors[:date_in_care]).to include("is not valid: Youth's Date in Care cannot be a future date.")
        end
      end

      it "accepts organization-local today in Asia/Kolkata even when UTC is still the previous day" do
        kolkata_org = build(:casa_org, time_zone: "Asia/Kolkata")
        kolkata_zone = ActiveSupport::TimeZone["Asia/Kolkata"]
        travel_to Time.utc(2026, 11, 24, 20, 0, 0) do # 2026-11-25 01:30 IST
          casa_case = CasaCase.new(
            casa_org: kolkata_org,
            case_number: "CINA-IST-1",
            birth_month_year_youth: kolkata_zone.local(2026, 11, 25, 12, 0, 0),
            date_in_care: kolkata_zone.local(2026, 11, 25, 12, 0, 0)
          )
          casa_case.valid?
          expect(casa_case.errors[:birth_month_year_youth]).to be_empty
          expect(casa_case.errors[:date_in_care]).to be_empty
        end
      end
    end
  end

  describe "scopes" do
    describe ".due_date_passed" do
      subject { described_class.due_date_passed }

      context "when casa_case is present" do
        let!(:court_date) { create(:court_date, date: 3.days.ago) }
        let(:casa_case) { court_date.casa_case }

        it { is_expected.to include(casa_case) }
      end

      context "when casa_case is not present" do
        let!(:court_date) { create(:court_date, date: 3.days.from_now) }
        let(:casa_case) { court_date.casa_case }

        it { is_expected.not_to include(casa_case) }
      end

      context "with organization in America/Los_Angeles (negative UTC offset)" do
        let(:org_la) { create(:casa_org, time_zone: "America/Los_Angeles") }
        let(:case_today) { create(:casa_case, casa_org: org_la) }
        let(:case_yesterday) { create(:casa_case, casa_org: org_la) }

        # Local evening (5:00 PM PST on 2026-11-23) -> UTC has advanced to 2026-11-24 01:00:00
        let(:simulated_time) { Time.find_zone!("America/Los_Angeles").local(2026, 11, 23, 17, 0, 0) }

        before do
          Time.use_zone(org_la.time_zone_object) do
            create(:court_date, casa_case: case_today, date: Time.zone.local(2026, 11, 23, 9, 0, 0))
            create(:court_date, casa_case: case_yesterday, date: Time.zone.local(2026, 11, 22, 14, 0, 0))
          end
        end

        it "treats hearings scheduled for the local calendar date as active even when UTC is tomorrow" do
          travel_to simulated_time do
            org_la.with_time_zone do
              results = org_la.casa_cases.due_date_passed
              expect(results).to include(case_yesterday)
              expect(results).not_to include(case_today)
            end
          end
        end
      end

      context "with organization in Asia/Kolkata (half-hour positive UTC offset)" do
        let(:org_kolkata) { create(:casa_org, time_zone: "Asia/Kolkata") }
        let(:case_today) { create(:casa_case, casa_org: org_kolkata) }
        let(:case_yesterday) { create(:casa_case, casa_org: org_kolkata) }

        # Local early morning (2:00 AM IST on 2026-11-23) -> UTC is 2026-11-22 20:30:00 (yesterday in UTC)
        let(:simulated_time) { Time.find_zone!("Asia/Kolkata").local(2026, 11, 23, 2, 0, 0) }

        before do
          Time.use_zone(org_kolkata.time_zone_object) do
            create(:court_date, casa_case: case_today, date: Time.zone.local(2026, 11, 23, 11, 0, 0))
            create(:court_date, casa_case: case_yesterday, date: Time.zone.local(2026, 11, 22, 10, 0, 0))
          end
        end

        it "correctly evaluates deadlines when local day has arrived before UTC midnight" do
          travel_to simulated_time do
            org_kolkata.with_time_zone do
              results = org_kolkata.casa_cases.due_date_passed
              expect(results).to include(case_yesterday)
              expect(results).not_to include(case_today)
            end
          end
        end
      end

      context "with organization in Asia/Tokyo (positive UTC offset stored on previous UTC day)" do
        let(:org_tokyo) { create(:casa_org, time_zone: "Asia/Tokyo") }
        let(:case_today) { create(:casa_case, casa_org: org_tokyo) }

        # 10:00 AM JST on 2026-11-23 -> raw DB timestamp is 2026-11-22 15:00:00 UTC
        let(:simulated_time) { Time.find_zone!("Asia/Tokyo").local(2026, 11, 23, 10, 0, 0) }

        before do
          Time.use_zone(org_tokyo.time_zone_object) do
            create(:court_date, casa_case: case_today, date: Time.zone.local(2026, 11, 23, 14, 0, 0))
          end
        end

        it "does not drop today's court date stored on the previous UTC calendar day" do
          travel_to simulated_time do
            org_tokyo.with_time_zone do
              expect(org_tokyo.casa_cases.due_date_passed).not_to include(case_today)
            end
          end
        end
      end

      context "with two organizations on opposite sides of the UTC date boundary at the same instant" do
        let(:org_tokyo) { create(:casa_org, time_zone: "Asia/Tokyo") }
        let(:org_la) { create(:casa_org, time_zone: "America/Los_Angeles") }
        let(:case_tokyo) { create(:casa_case, casa_org: org_tokyo) }
        let(:case_la) { create(:casa_case, casa_org: org_la) }

        # Instant: 2026-11-23 20:00:00 UTC
        # In Tokyo (+9): 2026-11-24 05:00:00 (tomorrow)
        # In LA (-8):    2026-11-23 12:00:00 (today)
        let(:simulated_utc) { Time.utc(2026, 11, 23, 20, 0, 0) }

        before do
          Time.use_zone(org_tokyo.time_zone_object) do
            create(:court_date, casa_case: case_tokyo, date: Time.zone.local(2026, 11, 23, 10, 0, 0))
          end
          Time.use_zone(org_la.time_zone_object) do
            create(:court_date, casa_case: case_la, date: Time.zone.local(2026, 11, 23, 14, 0, 0))
          end
        end

        it "evaluates Tokyo hearing as past due and LA hearing as active at the exact same UTC instant" do
          travel_to simulated_utc do
            org_tokyo.with_time_zone do
              expect(org_tokyo.casa_cases.due_date_passed).to include(case_tokyo)
            end

            org_la.with_time_zone do
              expect(org_la.casa_cases.due_date_passed).not_to include(case_la)
            end
          end
        end
      end

      context "when a case becomes overdue precisely after its local midnight advances" do
        let(:org) { create(:casa_org, time_zone: "America/New_York") }
        let(:casa_case) { create(:casa_case, casa_org: org) }

        before do
          Time.use_zone(org.time_zone_object) do
            create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 11, 23, 10, 0, 0))
          end
        end

        it "is active at 11:59:59 PM local time and becomes past due at 12:00:01 AM local time" do
          org.with_time_zone do
            travel_to Time.zone.local(2026, 11, 23, 23, 59, 59) do
              expect(org.casa_cases.due_date_passed).not_to include(casa_case)
            end

            travel_to Time.zone.local(2026, 11, 24, 0, 0, 1) do
              expect(org.casa_cases.due_date_passed).to include(casa_case)
            end
          end
        end
      end

      context "with explicit as_of argument" do
        let(:org) { create(:casa_org, time_zone: "America/Chicago") }
        let(:casa_case) { create(:casa_case, casa_org: org) }

        before do
          Time.use_zone(org.time_zone_object) do
            create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 11, 25, 10, 0, 0))
          end
        end

        it "accepts a Date without using Date#to_time" do
          org.with_time_zone do
            # Evaluated as of Nov 25 -> hearing is today, not past due
            expect(org.casa_cases.due_date_passed(Date.new(2026, 11, 25))).not_to include(casa_case)
            # Evaluated as of Nov 26 -> hearing was yesterday, past due
            expect(org.casa_cases.due_date_passed(Date.new(2026, 11, 26))).to include(casa_case)
          end
        end

        it "accepts a TimeWithZone and Date String" do
          org.with_time_zone do
            time_cutoff = Time.zone.local(2026, 11, 26, 8, 0, 0)
            expect(org.casa_cases.due_date_passed(time_cutoff)).to include(casa_case)
            expect(org.casa_cases.due_date_passed("2026-11-26")).to include(casa_case)
          end
        end
      end

      context "when called with no organization context or missing active timezone" do
        let!(:court_date) { create(:court_date, date: 2.days.ago) }
        let(:casa_case) { court_date.casa_case }

        it "safely executes using fallback timezone" do
          expect(described_class.due_date_passed).to include(casa_case)
        end
      end
    end

    describe ".birthday_next_month" do
      subject { described_class.birthday_next_month }

      context "when a youth has a birthday next month" do
        let(:casa_case) { create(:casa_case, birth_month_year_youth: 10.years.ago + 1.month) }

        it { is_expected.to include(casa_case) }
      end

      context "when no youth has a birthday next month" do
        let(:casa_case) { create(:casa_case) }

        it { is_expected.to be_empty }
      end
    end
  end

  describe ".unassigned_volunteers" do
    let!(:casa_case) { create(:casa_case) }
    let!(:volunteer_same_org) { create(:volunteer, display_name: "Yelena Belova", casa_org: casa_case.casa_org) }
    let!(:volunteer_same_org_1_with_cases) { create(:volunteer, :with_casa_cases, display_name: "Natasha Romanoff", casa_org: casa_case.casa_org) }
    let!(:volunteer_same_org_2_with_cases) { create(:volunteer, :with_casa_cases, display_name: "Melina Vostokoff", casa_org: casa_case.casa_org) }
    let!(:volunteer_different_org) { create(:volunteer, casa_org: create(:casa_org)) }

    it "only shows volunteers for the current volunteers organization" do
      expect(casa_case.unassigned_volunteers).to include(volunteer_same_org)
      expect(casa_case.unassigned_volunteers).not_to include(volunteer_different_org)
    end

    it "sorts volunteers by display name with no cases to the top" do
      expect(casa_case.unassigned_volunteers).to contain_exactly(volunteer_same_org, volunteer_same_org_2_with_cases, volunteer_same_org_1_with_cases)
    end
  end

  describe ".ordered" do
    it "orders the casa cases by updated at date" do
      very_old_casa_case = create(:casa_case, updated_at: 5.days.ago)
      old_casa_case = create(:casa_case, updated_at: 1.day.ago)
      new_casa_case = create(:casa_case)

      ordered_casa_cases = described_class.ordered

      expect(ordered_casa_cases.map(&:id)).to eq [new_casa_case.id, old_casa_case.id, very_old_casa_case.id]
    end
  end

  describe ".actively_assigned_to" do
    it "only returns cases actively assigned to a volunteer" do
      current_user = build(:volunteer)
      inactive_case = build(:casa_case, casa_org: current_user.casa_org)
      build_stubbed(:case_assignment, casa_case: inactive_case, volunteer: current_user, active: false)
      active_cases = create_list(:casa_case, 2, casa_org: current_user.casa_org)
      active_cases.each do |casa_case|
        create(:case_assignment, casa_case: casa_case, volunteer: current_user, active: true)
      end

      other_user = build(:volunteer)
      other_active_case = build(:casa_case, casa_org: other_user.casa_org)
      other_inactive_case = build(:casa_case, casa_org: other_user.casa_org)
      create(:case_assignment, casa_case: other_active_case, volunteer: other_user, active: true)
      create(
        :case_assignment,
        casa_case: other_inactive_case, volunteer: other_user, active: false
      )

      assert_equal active_cases.map(&:case_number).sort, described_class.actively_assigned_to(current_user).map(&:case_number).sort
    end
  end

  describe ".not_assigned" do
    it "only returns cases NOT actively assigned to ANY volunteer" do
      current_user = create(:volunteer)

      never_assigned_case = create(:casa_case, casa_org: current_user.casa_org)

      inactive_case = create(:casa_case, casa_org: current_user.casa_org)
      create(:case_assignment, casa_case: inactive_case, volunteer: current_user, active: false)
      active_cases = create_list(:casa_case, 2, casa_org: current_user.casa_org)
      active_cases.each do |casa_case|
        create(:case_assignment, casa_case: casa_case, volunteer: current_user, active: true)
      end

      other_user = create(:volunteer)
      other_active_case = create(:casa_case, casa_org: other_user.casa_org)
      other_inactive_case = create(:casa_case, casa_org: other_user.casa_org)
      create(:case_assignment, casa_case: other_active_case, volunteer: other_user, active: true)
      create(
        :case_assignment,
        casa_case: other_inactive_case, volunteer: other_user, active: false
      )

      expect(described_class.not_assigned(current_user.casa_org)).to contain_exactly(never_assigned_case, inactive_case, other_inactive_case)
    end
  end

  describe ".should_transition" do
    it "returns only youth who should have transitioned but have not" do
      not_transitioned_13_yo = create(:casa_case,
        birth_month_year_youth: Date.current - 13.years)
      already_transitioned_15_yo = create(:casa_case,
        birth_month_year_youth: Date.current - 15.years)
      should_transition_14_yo = create(:casa_case,
        birth_month_year_youth: Date.current - 14.years)
      cases = CasaCase.should_transition
      aggregate_failures do
        expect(cases.length).to eq 2
        expect(cases.include?(should_transition_14_yo)).to eq true
        expect(cases.include?(already_transitioned_15_yo)).to eq true
        expect(cases.include?(not_transitioned_13_yo)).to eq false
      end
    end
  end

  describe "#active_case_assignments" do
    it "only includes active assignments" do
      casa_org = create(:casa_org)
      casa_case = create(:casa_case, casa_org: casa_org)
      case_assignments = 2.times.map { create(:case_assignment, casa_case: casa_case, volunteer: create(:volunteer, casa_org: casa_org)) }

      expect(casa_case.active_case_assignments).to match_array case_assignments

      case_assignments.first.update(active: false)
      expect(casa_case.reload.active_case_assignments).to eq [case_assignments.last]
    end
  end

  describe "#add_emancipation_category" do
    let(:casa_case) { create(:casa_case) }
    let(:emancipation_category) { create(:emancipation_category) }

    it "associates an emancipation category with the case when passed the id of the category" do
      expect {
        casa_case.add_emancipation_category(emancipation_category.id)
      }.to change { casa_case.emancipation_categories.count }.from(0).to(1)
    end
  end

  describe "#add_emancipation_option" do
    let(:casa_case) { create(:casa_case) }
    let(:emancipation_category) { build(:emancipation_category, mutually_exclusive: true) }
    let(:emancipation_option_a) { create(:emancipation_option, emancipation_category: emancipation_category) }
    let(:emancipation_option_b) { create(:emancipation_option, emancipation_category: emancipation_category, name: "Not the same name as option A to satisfy unique contraints") }

    it "associates an emancipation option with the case when passed the id of the option" do
      expect {
        casa_case.add_emancipation_option(emancipation_option_a.id)
      }.to change { casa_case.emancipation_options.count }.from(0).to(1)
    end

    it "raises an error when attempting to add multiple options belonging to a mutually exclusive category" do
      expect {
        casa_case.add_emancipation_option(emancipation_option_a.id)
        casa_case.add_emancipation_option(emancipation_option_b.id)
      }.to raise_error("Attempted adding multiple options belonging to a mutually exclusive category")
    end
  end

  describe "#assigned_volunteers" do
    let(:casa_org) { create(:casa_org) }
    let(:casa_case) { build(:casa_case, casa_org: casa_org) }
    let(:volunteer1) { build(:volunteer, casa_org: casa_org) }
    let(:volunteer2) { build(:volunteer, casa_org: casa_org) }
    let!(:case_assignment1) { create(:case_assignment, casa_case: casa_case, volunteer: volunteer1) }
    let!(:case_assignment2) { create(:case_assignment, casa_case: casa_case, volunteer: volunteer2) }

    it "only includes volunteers through active assignments" do
      expect(casa_case.assigned_volunteers.order(:id)).to eq [volunteer1, volunteer2].sort_by(&:id)

      case_assignment1.update(active: false)
      expect(casa_case.reload.assigned_volunteers).to eq [volunteer2]
    end

    it "only includes active volunteers" do
      expect(casa_case.assigned_volunteers.order(:id)).to eq [volunteer1, volunteer2].sort_by(&:id)

      volunteer1.update(active: false)
      expect(casa_case.reload.assigned_volunteers).to eq [volunteer2]
    end
  end

  describe "#clear_court_dates" do
    context "when court date has passed" do
      it "sets court report as unsubmitted" do
        casa_case = build(:casa_case, court_report_status: :submitted)
        casa_case.clear_court_dates

        expect(casa_case.court_report_status).to eq "not_submitted"
      end
    end
  end

  describe "#court_report_status" do
    subject { casa_case.court_report_status = court_report_status }

    let(:casa_case) { build(:casa_case) }

    let(:submitted_time) { Time.parse("Sun Nov 08 11:06:20 2020") }
    let(:the_future) { submitted_time + 2.days }

    before do
      travel_to submitted_time
    end

    context "when the case is already submitted" do
      let(:casa_case) { build(:casa_case, court_report_status: :submitted, court_report_submitted_at: submitted_time) }

      before do
        travel_to the_future
      end

      context "when the status is completed" do
        let(:court_report_status) { :completed }

        it "completes the court report and does not update time" do
          expect(subject).to eq :completed
          expect(casa_case.court_report_submitted_at).to eq(submitted_time)
        end
      end

      context "when the status is not_submitted" do
        let(:court_report_status) { :not_submitted }

        it "clears submission date and value" do
          expect(subject).to eq :not_submitted
          expect(casa_case.court_report_submitted_at).to be_nil
        end
      end
    end

    context "when status is submitted" do
      let(:court_report_status) { :submitted }

      it "tracks the court report submission" do
        expect(subject).to eq :submitted
        expect(casa_case.court_report_submitted_at).to eq(submitted_time)
      end
    end

    context "when the status is in review" do
      let(:court_report_status) { :in_review }

      it "tracks the court report submission" do
        expect(subject).to eq :in_review
        expect(casa_case.court_report_submitted_at).to eq(submitted_time)
      end
    end
  end

  describe "#next_court_date" do
    let(:org) { create(:casa_org, time_zone: "America/New_York") }
    let(:casa_case) { create(:casa_case, casa_org: org) }
    let(:frozen_time) { Time.find_zone!("America/New_York").local(2026, 11, 23, 14, 0, 0) }

    it "selects hearings on or after local midnight in the organization's timezone" do
      travel_to frozen_time do
        today_hearing = create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 11, 23, 9, 0, 0))
        create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 11, 30, 9, 0, 0))

        expect(casa_case.next_court_date).to eq(today_hearing)
      end
    end

    it "guarantees loaded vs unloaded parity" do
      travel_to frozen_time do
        create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 11, 20, 9, 0, 0))
        next_cd = create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 11, 25, 9, 0, 0))
        create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 12, 1, 9, 0, 0))

        # 1. Unloaded SQL branch
        unloaded_result = casa_case.next_court_date

        # 2. Loaded Enumerable branch
        casa_case.court_dates.reload
        expect(casa_case.court_dates.loaded?).to be true
        loaded_result = casa_case.next_court_date

        expect(loaded_result).to eq(unloaded_result)
        expect(loaded_result).to eq(next_cd)
      end
    end

    it "resolves ties with identical timestamps deterministically by id" do
      travel_to frozen_time do
        cd1 = create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 12, 1, 10, 0, 0))
        _cd2 = create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 12, 1, 10, 0, 0))

        # Unloaded
        expect(casa_case.next_court_date).to eq(cd1)

        # Loaded
        casa_case.court_dates.reload
        expect(casa_case.next_court_date).to eq(cd1)
      end
    end

    it "safely evaluates unsaved built records without error when association is loaded" do
      travel_to frozen_time do
        casa_case.court_dates.load
        built_cd = casa_case.court_dates.build(date: Time.zone.local(2026, 11, 24, 10, 0, 0))
        expect(casa_case.court_dates.loaded?).to be true
        expect(casa_case.next_court_date).to eq(built_cd)
      end
    end

    it "safely ignores unsaved built records with nil date when association is loaded" do
      travel_to frozen_time do
        future_cd = create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 11, 25, 10, 0, 0))
        casa_case.court_dates.load
        casa_case.court_dates.build(date: nil)

        expect(casa_case.court_dates.loaded?).to be true
        expect { casa_case.next_court_date }.not_to raise_error
        expect(casa_case.next_court_date).to eq(future_cd)
      end
    end

    it "returns nil without error when the only associated record has a nil date" do
      travel_to frozen_time do
        casa_case.court_dates.load
        casa_case.court_dates.build(date: nil)
        expect(casa_case.court_dates.loaded?).to be true
        expect { expect(casa_case.next_court_date).to be_nil }.not_to raise_error
      end
    end

    it "excludes unsaved records from unloaded queries" do
      travel_to frozen_time do
        _built_cd = casa_case.court_dates.build(date: Time.zone.local(2026, 11, 24, 10, 0, 0))
        expect(casa_case.court_dates.loaded?).to be false
        expect(casa_case.next_court_date).to be_nil
      end
    end

    it "handles daylight saving transition day accurately (spring forward)" do
      spring_forward_day = Time.find_zone!("America/New_York").local(2026, 3, 8, 12, 0, 0)
      travel_to spring_forward_day do
        hearing = create(:court_date, casa_case: casa_case, date: Time.zone.local(2026, 3, 8, 9, 0, 0))
        expect(casa_case.next_court_date).to eq(hearing)
      end
    end
  end

  describe "#most_recent_past_court_date" do
    let(:casa_case) { create(:casa_case) }

    it "returns the latest past court date" do
      most_recent_past_court_date = create(:court_date, date: 3.months.ago)

      casa_case.court_dates << create(:court_date, date: 9.months.ago)
      casa_case.court_dates << most_recent_past_court_date
      casa_case.court_dates << create(:court_date, date: 15.months.ago)

      expect(casa_case.most_recent_past_court_date).to eq(most_recent_past_court_date)
    end

    context "with timezone awareness and loaded parity" do
      let(:org) { create(:casa_org, time_zone: "America/New_York") }
      let(:tz_case) { create(:casa_case, casa_org: org) }
      let(:frozen_time) { Time.find_zone!("America/New_York").local(2026, 11, 23, 14, 0, 0) }

      it "returns the latest past court date before the start of the local day" do
        travel_to frozen_time do
          past_cd = create(:court_date, casa_case: tz_case, date: Time.zone.local(2026, 11, 22, 16, 0, 0))
          create(:court_date, casa_case: tz_case, date: Time.zone.local(2026, 11, 10, 9, 0, 0))
          create(:court_date, casa_case: tz_case, date: Time.zone.local(2026, 11, 23, 9, 0, 0)) # Today's hearing

          expect(tz_case.most_recent_past_court_date).to eq(past_cd)
        end
      end

      it "guarantees loaded vs unloaded parity and deterministic tie-breaking for past dates" do
        travel_to frozen_time do
          _cd1 = create(:court_date, casa_case: tz_case, date: Time.zone.local(2026, 11, 1, 9, 0, 0))
          cd2 = create(:court_date, casa_case: tz_case, date: Time.zone.local(2026, 11, 1, 9, 0, 0))

          # Unloaded
          unloaded_result = tz_case.most_recent_past_court_date

          # Loaded
          tz_case.court_dates.reload
          expect(tz_case.court_dates.loaded?).to be true
          loaded_result = tz_case.most_recent_past_court_date

          expect(loaded_result).to eq(unloaded_result)
          expect(loaded_result).to eq(cd2)
        end
      end

      it "safely evaluates unsaved built records without error when association is loaded" do
        travel_to frozen_time do
          tz_case.court_dates.load
          built_past = tz_case.court_dates.build(date: Time.zone.local(2026, 11, 20, 10, 0, 0))
          expect(tz_case.court_dates.loaded?).to be true
          expect(tz_case.most_recent_past_court_date).to eq(built_past)
        end
      end

      it "safely ignores unsaved built records with nil date when association is loaded" do
        travel_to frozen_time do
          past_cd = create(:court_date, casa_case: tz_case, date: Time.zone.local(2026, 11, 20, 10, 0, 0))
          tz_case.court_dates.load
          tz_case.court_dates.build(date: nil)

          expect(tz_case.court_dates.loaded?).to be true
          expect { tz_case.most_recent_past_court_date }.not_to raise_error
          expect(tz_case.most_recent_past_court_date).to eq(past_cd)
        end
      end

      it "returns nil without error when the only associated record has a nil date" do
        travel_to frozen_time do
          tz_case.court_dates.load
          tz_case.court_dates.build(date: nil)
          expect(tz_case.court_dates.loaded?).to be true
          expect { expect(tz_case.most_recent_past_court_date).to be_nil }.not_to raise_error
        end
      end

      it "excludes unsaved records from unloaded queries" do
        travel_to frozen_time do
          _built_past = tz_case.court_dates.build(date: Time.zone.local(2026, 11, 20, 10, 0, 0))
          expect(tz_case.court_dates.loaded?).to be false
          expect(tz_case.most_recent_past_court_date).to be_nil
        end
      end
    end
  end

  describe "#court_report_default_start_date" do
    let(:casa_case) { create(:casa_case) }

    it "is the last past court date" do
      casa_case.court_dates << create(:court_date, date: 9.months.ago)
      last_hearing = create(:court_date, date: 3.months.ago)
      casa_case.court_dates << last_hearing

      expect(casa_case.court_report_default_start_date).to eq(last_hearing.date.to_date)
    end

    it "ignores a future court date" do
      last_hearing = create(:court_date, date: 2.months.ago)
      casa_case.court_dates << last_hearing
      casa_case.court_dates << create(:court_date, date: 1.month.from_now)

      expect(casa_case.court_report_default_start_date).to eq(last_hearing.date.to_date)
    end

    it "falls back to the day the case was opened when there is no past court date" do
      casa_case.court_dates << create(:court_date, date: 1.month.from_now)

      expect(casa_case.court_report_default_start_date).to eq(casa_case.created_at.to_date)
    end
  end

  describe "#formatted_latest_court_date" do
    let(:casa_case) { create(:casa_case) }

    before do
      travel_to Date.new(2021, 1, 1)
    end

    context "with a past court date" do
      it "returns the latest past court date as a formatted string" do
        most_recent_past_court_date = create(:court_date, date: 3.months.ago)

        casa_case.court_dates << create(:court_date, date: 9.months.ago)
        casa_case.court_dates << most_recent_past_court_date
        casa_case.court_dates << create(:court_date, date: 15.months.ago)

        expect(casa_case.formatted_latest_court_date).to eq("October 01, 2020") # 3 months before 1/1/21
      end
    end

    context "without a past court date" do
      it "returns the current day as a formatted string" do
        allow(casa_case).to receive(:most_recent_past_court_date).and_return(nil)

        expect(casa_case.formatted_latest_court_date).to eq("January 01, 2021")
      end
    end
  end

  describe "#remove_emancipation_category" do
    let(:casa_case) { create(:casa_case) }
    let(:emancipation_category) { build(:emancipation_category) }

    it "dissociates an emancipation category with the case when passed the id of the category" do
      casa_case.emancipation_categories << emancipation_category

      expect {
        casa_case.remove_emancipation_category(emancipation_category.id)
      }.to change { casa_case.emancipation_categories.count }.from(1).to(0)
    end
  end

  describe "#remove_emancipation_option" do
    let(:casa_case) { create(:casa_case) }
    let(:emancipation_option) { build(:emancipation_option) }

    it "dissociates an emancipation option with the case when passed the id of the option" do
      casa_case.emancipation_options << emancipation_option

      expect {
        casa_case.remove_emancipation_option(emancipation_option.id)
      }.to change { casa_case.emancipation_options.count }.from(1).to(0)
    end
  end

  describe "#update_cleaning_contact_types" do
    it "cleans up contact types before saving" do
      group = build(:contact_type_group)
      type1 = build(:contact_type, contact_type_group: group)
      type2 = create(:contact_type, contact_type_group: group)

      casa_case = create(:casa_case, contact_types: [type1])

      expect(casa_case.casa_case_contact_types.count).to be 1
      expect(casa_case.contact_types).to contain_exactly(type1)

      casa_case.update_cleaning_contact_types({contact_type_ids: [type2.id]})

      expect(casa_case.casa_case_contact_types.count).to be 1
      expect(casa_case.contact_types.reload).to contain_exactly(type2)
    end
  end

  describe "report submission" do
    let(:bad_case) { build(:casa_case) }

    # Creating a case whith a status other than not_submitted and a nil submission date
    it "rejects cases with a court report status, but no submission date" do
      bad_case.court_report_status = :in_review
      bad_case.court_report_submitted_at = nil
      bad_case.valid?

      expect(bad_case.errors[:court_report_status]).to include(
        "Court report submission date can't be nil if status is anything but not_submitted."
      )
    end

    it "rejects cases with a submission date, but no status" do
      bad_case.court_report_status = :not_submitted
      bad_case.court_report_submitted_at = DateTime.now
      bad_case.valid?

      expect(bad_case.errors[:court_report_submitted_at]).to include(
        "Submission date must be nil if court report status is not submitted."
      )
    end
  end

  describe "slug" do
    let(:casa_case) { create(:casa_case, case_number: "CINA-21-1234") }

    it "is parameterized from the case number" do
      expect(casa_case.slug).to eq "cina-21-1234"
    end

    it "updates when the case number changes" do
      casa_case.case_number = "CINA-21-1234-changed"
      casa_case.save
      expect(casa_case.slug).to eq "cina-21-1234-changed"
    end
  end
end
