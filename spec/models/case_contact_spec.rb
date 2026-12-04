require "rails_helper"

RSpec.describe CaseContact, type: :model do
  it { is_expected.to have_many(:contact_topic_answers).dependent(:destroy) }
  it { is_expected.to validate_numericality_of(:miles_driven).is_less_than 10_000 }
  it { is_expected.to validate_numericality_of(:miles_driven).is_greater_than_or_equal_to 0 }
  it { is_expected.to belong_to(:creator) }
  it { is_expected.to have_one(:casa_org).through(:casa_case) }
  it { is_expected.to have_one(:creator_casa_org).through(:creator) }

  context "status is active" do
    it "belongs to a creator" do
      case_contact = build_stubbed(:case_contact, creator: nil)
      expect(case_contact).not_to be_valid
      expect(case_contact.errors[:creator]).to eq(["must exist"])
    end

    it "belongs to a casa case" do
      case_contact = build_stubbed(:case_contact, casa_case: nil)
      expect(case_contact).not_to be_valid
      expect(case_contact.errors[:casa_case_id]).to eq(["can't be blank"])
    end

    it "defaults miles_driven to zero" do
      case_contact = build_stubbed(:case_contact)
      expect(case_contact.miles_driven).to eq 0
    end

    it "validates presence of occurred_at" do
      case_contact = build(:case_contact, occurred_at: nil)
      expect(case_contact).not_to be_valid
      expect(case_contact.errors[:occurred_at]).to eq(["can't be blank"])
    end

    it "validates duration_minutes can be less than 15 minutes." do
      case_contact = build_stubbed(:case_contact, duration_minutes: 10)
      expect(case_contact).to be_valid
    end

    it "verifies occurred at is not in the future" do
      case_contact = build_stubbed(:case_contact, occurred_at: 1.week.from_now)
      expect(case_contact).not_to be_valid
      expect(case_contact.errors[:occurred_at]).to eq(["can't be in the future"])
    end

    it "evaluates the future cutoff at validation time, not class-load time" do
      # Regression guard: the cutoff is a lambda, so it tracks the current clock. With the old
      # class-load-time value, a date "future" relative to a travelled clock would pass.
      travel_to Time.zone.local(2020, 6, 15) do
        expect(build_stubbed(:case_contact, occurred_at: Time.zone.local(2020, 6, 15))).to be_valid
        future = build_stubbed(:case_contact, occurred_at: Time.zone.local(2020, 6, 20))
        expect(future).not_to be_valid
        expect(future.errors[:occurred_at]).to eq(["can't be in the future"])
      end
    end

    it "verifies occurred at is not before 1/1/1989" do
      case_contact = build_stubbed(:case_contact, occurred_at: "1984-01-01".to_date)
      expect(case_contact).not_to be_valid
      expect(case_contact.errors[:occurred_at]).to eq(["can't be prior to 01/01/1989"])
    end

    it "validates want_driving_reimbursement can be true when miles_driven is positive" do
      case_contact = build_stubbed(:case_contact, want_driving_reimbursement: true, miles_driven: 1)
      expect(case_contact).to be_valid
    end

    it "validates want_driving_reimbursement cannot be true when miles_driven is nil" do
      case_contact = build_stubbed(:case_contact, want_driving_reimbursement: true, miles_driven: nil)
      expect(case_contact).not_to be_valid
      expect(case_contact.errors[:miles_driven]).to include("must be entered to receive driving reimbursement")
    end

    it "validates want_driving_reimbursement cannot be true when miles_driven is not positive" do
      case_contact = build_stubbed(:case_contact, want_driving_reimbursement: true, miles_driven: 0)
      expect(case_contact).not_to be_valid
      expect(case_contact.errors[:miles_driven]).to include("must be entered to receive driving reimbursement")
    end

    it "validates that contact_made cannot be null" do
      case_contact = build_stubbed(:case_contact, contact_made: nil)
      expect(case_contact).not_to be_valid
      expect(case_contact.errors.full_messages).to include("Contact made must be true or false")
    end

    it "can be updated even if it is old" do
      case_contact = build_stubbed(:case_contact)
      case_contact.occurred_at = 1.year.ago
      expect(case_contact).to be_valid
    end

    it "can be updated for 30 days after end of quarter" do
      expect(build_stubbed(:case_contact, occurred_at: 4.months.ago + 1.day)).to be_valid
    end
  end

  context "status is started" do
    it "ignores some validations" do
      case_contact = build_stubbed(:case_contact, :started_status, want_driving_reimbursement: true)
      expect(case_contact.casa_case).to be_nil
      expect(case_contact.medium_type).to be_nil
      expect(case_contact.draft_case_ids).to eq []
      expect(case_contact.occurred_at).to be_nil
      expect(case_contact.miles_driven).to be 0
      expect(case_contact.volunteer_address).to be_nil
      expect(case_contact).to be_valid
    end
  end

  context "status is details" do
    it "ignores some validations" do
      case_contact = build_stubbed(:case_contact, :details_status)
      expect(case_contact.casa_case).to be_nil
      expect(case_contact).to be_valid
    end

    it "requires medium type" do
      case_contact = build_stubbed(:case_contact, :details_status, medium_type: nil)
      expect(case_contact).not_to be_valid
      expect(case_contact.errors.full_messages).to include("Medium type can't be blank")
    end

    it "requires a case to be selected" do
      case_contact = build_stubbed(:case_contact, :details_status, draft_case_ids: [])
      expect(case_contact).not_to be_valid
      expect(case_contact.errors.full_messages).to include("CASA case must be selected")
    end

    it "requires occurred at" do
      case_contact = build_stubbed(:case_contact, :details_status, occurred_at: nil)
      expect(case_contact).not_to be_valid
      expect(case_contact.errors.full_messages).to include("Date can't be blank")
    end

    it "requires duration minutes" do
      obj = build_stubbed(:case_contact, :details_status, duration_minutes: nil)
      expect(obj).not_to be_valid
      expect(obj.errors.full_messages).to include("Duration minutes can't be blank")
    end

    it "validates miles driven if want reimbursement" do
      obj = build_stubbed(:case_contact, :details_status, want_driving_reimbursement: true)
      expect(obj).not_to be_valid
      expect(obj.errors.full_messages).to include("Miles driven must be entered to receive driving reimbursement")
    end
  end

  describe "#update_cleaning_contact_types" do
    it "cleans up contact types before saving" do
      group = build_stubbed(:contact_type_group)
      type1 = build(:contact_type, contact_type_group: group)
      type2 = create(:contact_type, contact_type_group: group)

      case_contact = create(:case_contact, contact_types: [type1])

      expect(case_contact.case_contact_contact_types.count).to be 1
      expect(case_contact.contact_types).to contain_exactly(type1)

      case_contact.update_cleaning_contact_types(contact_type_ids: [type2.id])

      expect(case_contact.case_contact_contact_types.count).to eq 1
      expect(case_contact.contact_types.reload).to contain_exactly(type2)
    end
  end

  describe "scopes" do
    describe "date related scopes" do
      let!(:case_contacts) do
        [
          create(:case_contact, occurred_at: Time.zone.yesterday - 1),
          create(:case_contact, occurred_at: Time.zone.yesterday),
          create(:case_contact, occurred_at: Time.zone.today)
        ]
      end

      let(:date) { Time.zone.yesterday }

      describe ".occurred_starting_at" do
        subject(:occurred_starting_at) { described_class.occurred_starting_at(date) }

        context "with specified date" do
          it { is_expected.to contain_exactly(case_contacts.second, case_contacts.third) }
        end

        context "with no specified date" do
          let(:date) { nil }

          it { is_expected.to match_array(case_contacts) }
        end

        context "with blank string" do
          it "returns all contacts" do
            expect(described_class.occurred_starting_at("")).to match_array(case_contacts)
          end
        end

        context "with positive-offset organization timezone (Asia/Kolkata)" do
          let(:kolkata_zone) { ActiveSupport::TimeZone["Asia/Kolkata"] }
          let(:before_start) { create(:case_contact, occurred_at: kolkata_zone.local(2026, 11, 19, 23, 59, 59)) }
          let(:at_midnight) { create(:case_contact, occurred_at: kolkata_zone.local(2026, 11, 20, 0, 0, 0)) }
          let(:later_day) { create(:case_contact, occurred_at: kolkata_zone.local(2026, 11, 20, 14, 30, 0)) }

          it "includes local midnight and later contacts for Date and ISO String inputs" do
            ids = [before_start.id, at_midnight.id, later_day.id]
            Time.use_zone(kolkata_zone) do
              expect(described_class.where(id: ids).occurred_starting_at(Date.new(2026, 11, 20)))
                .to contain_exactly(at_midnight, later_day)
              expect(described_class.where(id: ids).occurred_starting_at("2026-11-20"))
                .to contain_exactly(at_midnight, later_day)
            end
          end
        end

        context "with exact Time and TimeWithZone inputs" do
          let(:before_cutoff) { create(:case_contact, occurred_at: Time.utc(2026, 11, 20, 11, 59, 59)) }
          let(:at_cutoff) { create(:case_contact, occurred_at: Time.utc(2026, 11, 20, 12, 0, 0)) }

          it "preserves exact timestamp precision" do
            scoped = described_class.where(id: [before_cutoff.id, at_cutoff.id])
            expect(scoped.occurred_starting_at(Time.utc(2026, 11, 20, 12, 0, 0))).to contain_exactly(at_cutoff)
            expect(scoped.occurred_starting_at(Time.find_zone("UTC").local(2026, 11, 20, 12, 0, 0))).to contain_exactly(at_cutoff)
          end
        end
      end

      describe ".occurred_between" do
        context "with blank or omitted bounds" do
          it "returns all contacts when either bound is blank" do
            expect(described_class.occurred_between(nil, "2026-11-20")).to match_array(case_contacts)
            expect(described_class.occurred_between("2026-11-20", "")).to match_array(case_contacts)
          end
        end

        context "with positive and negative UTC offset timezones" do
          it "interprets Date and ISO String bounds in Asia/Kolkata from start midnight to end-of-day" do
            kolkata_zone = ActiveSupport::TimeZone["Asia/Kolkata"]
            before_start = create(:case_contact, occurred_at: kolkata_zone.local(2026, 11, 19, 23, 59, 59))
            start_midnight = create(:case_contact, occurred_at: kolkata_zone.local(2026, 11, 20, 0, 0, 0))
            end_midday = create(:case_contact, occurred_at: kolkata_zone.local(2026, 11, 21, 15, 0, 0))
            end_of_day = create(:case_contact, occurred_at: kolkata_zone.local(2026, 11, 21, 23, 59, 59))
            after_end = create(:case_contact, occurred_at: kolkata_zone.local(2026, 11, 22, 0, 0, 0))
            ids = [before_start.id, start_midnight.id, end_midday.id, end_of_day.id, after_end.id]

            Time.use_zone(kolkata_zone) do
              expect(described_class.where(id: ids).occurred_between(Date.new(2026, 11, 20), Date.new(2026, 11, 21)))
                .to contain_exactly(start_midnight, end_midday, end_of_day)
              expect(described_class.where(id: ids).occurred_between("2026-11-20", "2026-11-21"))
                .to contain_exactly(start_midnight, end_midday, end_of_day)
            end
          end

          it "interprets Date and ISO String bounds in America/Los_Angeles at class and relation levels" do
            la_zone = ActiveSupport::TimeZone["America/Los_Angeles"]
            before_start = create(:case_contact, occurred_at: la_zone.local(2026, 11, 19, 23, 59, 59))
            start_midnight = create(:case_contact, occurred_at: la_zone.local(2026, 11, 20, 0, 0, 0))
            end_of_day = create(:case_contact, occurred_at: la_zone.local(2026, 11, 20, 23, 59, 59))
            after_end = create(:case_contact, occurred_at: la_zone.local(2026, 11, 21, 0, 0, 0))
            all_ids = [before_start.id, start_midnight.id, end_of_day.id, after_end.id]

            Time.use_zone(la_zone) do
              expect(described_class.occurred_between("2026-11-20", "2026-11-20").where(id: all_ids))
                .to contain_exactly(start_midnight, end_of_day)
              expect(described_class.where(id: all_ids).occurred_between(Date.new(2026, 11, 20), Date.new(2026, 11, 20)))
                .to contain_exactly(start_midnight, end_of_day)
            end
          end
        end

        context "with exact Time and TimeWithZone bounds" do
          it "preserves exact timestamp precision without expanding to full days" do
            before_start = create(:case_contact, occurred_at: Time.utc(2026, 11, 20, 9, 59, 59))
            in_range = create(:case_contact, occurred_at: Time.utc(2026, 11, 20, 12, 0, 0))
            after_end = create(:case_contact, occurred_at: Time.utc(2026, 11, 20, 15, 0, 1))
            scoped = described_class.where(id: [before_start.id, in_range.id, after_end.id])

            expect(scoped.occurred_between(Time.utc(2026, 11, 20, 10, 0, 0), Time.utc(2026, 11, 20, 15, 0, 0)))
              .to contain_exactly(in_range)
            utc_zone = Time.find_zone("UTC")
            expect(scoped.occurred_between(utc_zone.local(2026, 11, 20, 10, 0, 0), utc_zone.local(2026, 11, 20, 15, 0, 0)))
              .to contain_exactly(in_range)
          end
        end
      end

      describe ".occurred_ending_at" do
        subject(:occurred_ending_at) { described_class.occurred_ending_at(date) }

        context "with specified date" do
          it { is_expected.to contain_exactly(case_contacts.first, case_contacts.second) }
        end

        context "with no specified date" do
          let(:date) { nil }

          it { is_expected.to match_array(case_contacts) }
        end

        context "with a normalized CaseContact in a negative-offset organization" do
          let(:la_org) { create(:casa_org, time_zone: "America/Los_Angeles") }
          let(:la_case) { create(:casa_case, casa_org: la_org) }
          let(:la_user) { create(:user, casa_org: la_org) }
          let!(:on_date_contact) { create(:case_contact, casa_case: la_case, creator: la_user, occurred_at: "2026-11-20") }
          let!(:next_day_contact) { create(:case_contact, casa_case: la_case, creator: la_user, occurred_at: "2026-11-21") }

          it "includes the normalized contact for a Date upper bound" do
            result = described_class.where(id: [on_date_contact.id, next_day_contact.id]).occurred_ending_at(Date.new(2026, 11, 20))
            expect(result).to contain_exactly(on_date_contact)
          end

          it "includes the normalized contact for a date-only String upper bound" do
            result = described_class.where(id: [on_date_contact.id, next_day_contact.id]).occurred_ending_at("2026-11-20")
            expect(result).to contain_exactly(on_date_contact)
          end
        end

        context "with full-day Date vs exact Time upper bounds" do
          let!(:end_of_day_contact) { create(:case_contact, occurred_at: Time.utc(2026, 11, 20, 23, 59, 59)) }
          let!(:next_day_midnight_contact) { create(:case_contact, occurred_at: Time.utc(2026, 11, 21, 0, 0, 0)) }
          let!(:midday_contact) { create(:case_contact, occurred_at: Time.utc(2026, 11, 20, 12, 0, 0)) }
          let!(:after_midday_contact) { create(:case_contact, occurred_at: Time.utc(2026, 11, 20, 12, 0, 1)) }

          it "includes the full calendar day for a Date upper bound" do
            scoped = described_class.where(id: [end_of_day_contact.id, next_day_midnight_contact.id, midday_contact.id])
            expect(scoped.occurred_ending_at(Date.new(2026, 11, 20))).to contain_exactly(midday_contact, end_of_day_contact)
          end

          it "preserves exact precision for Time and TimeWithZone upper bounds" do
            scoped = described_class.where(id: [midday_contact.id, after_midday_contact.id, end_of_day_contact.id])
            expect(scoped.occurred_ending_at(Time.utc(2026, 11, 20, 12, 0, 0))).to contain_exactly(midday_contact)
            expect(scoped.occurred_ending_at(Time.find_zone("UTC").local(2026, 11, 20, 12, 0, 0))).to contain_exactly(midday_contact)
          end
        end
      end
    end

    describe ".contact_type" do
      subject(:contact_type) { described_class.contact_type([youth_type.id, supervisor_type.id]) }

      let(:group) { build(:contact_type_group) }
      let(:youth_type) { build(:contact_type, name: "Youth", contact_type_group: group) }
      let(:supervisor_type) { build(:contact_type, name: "Supervisor", contact_type_group: group) }
      let(:parent_type) { build(:contact_type, name: "Parent", contact_type_group: group) }

      let!(:case_contacts_to_match) do
        [
          create(:case_contact, contact_types: [youth_type, supervisor_type]),
          create(:case_contact, contact_types: [supervisor_type]),
          create(:case_contact, contact_types: [youth_type, parent_type])
        ]
      end

      let!(:other_case_contact) { build_stubbed(:case_contact, contact_types: [parent_type]) }

      it { is_expected.to match_array(case_contacts_to_match) }
    end

    describe ".contact_made" do
      context "with both option" do
        it "returns case contacts filtered by contact made option" do
          case_contact_1 = create(:case_contact, contact_made: false)
          case_contact_2 = create(:case_contact, contact_made: true)

          expect(CaseContact.contact_made("")).to contain_exactly(case_contact_1, case_contact_2)
        end
      end

      context "with yes option" do
        it "returns case contacts filtered by contact made option" do
          case_contact = create(:case_contact, contact_made: true)
          build_stubbed(:case_contact, contact_made: false)

          expect(CaseContact.contact_made(true)).to contain_exactly(case_contact)
        end
      end

      context "with no option" do
        it "returns case contacts filtered by contact made option" do
          case_contact = create(:case_contact, contact_made: false)
          build_stubbed(:case_contact, contact_made: true)

          expect(CaseContact.contact_made(false)).to contain_exactly(case_contact)
        end
      end
    end

    describe ".has_transitioned" do
      let(:casa_case_1) { create(:casa_case, birth_month_year_youth: 15.years.ago) }
      let(:casa_case_2) { create(:casa_case, birth_month_year_youth: 10.years.ago) }

      context "with both option" do
        let!(:case_contact_1) { create(:case_contact, {casa_case: casa_case_1}) }
        let!(:case_contact_2) { create(:case_contact, {casa_case: casa_case_2}) }

        it "returns case contacts filtered by contact made option" do
          expect(described_class.has_transitioned).to contain_exactly(case_contact_1, case_contact_2)
        end
      end

      context "with true option" do
        let!(:case_contact_1) { create(:case_contact, {casa_case: casa_case_1}) }
        let!(:case_contact_2) { create(:case_contact, {casa_case: casa_case_2}) }

        it "returns case contacts filtered by contact made option" do
          expect(described_class.has_transitioned(true)).to contain_exactly(case_contact_1)
        end
      end

      context "with false option" do
        let!(:case_contact_1) { create(:case_contact, {casa_case: casa_case_1}) }
        let!(:case_contact_2) { create(:case_contact, {casa_case: casa_case_2}) }

        it "returns case contacts filtered by contact made option" do
          expect(described_class.has_transitioned(false)).to contain_exactly(case_contact_2)
        end
      end
    end

    describe ".want_driving_reimbursement" do
      context "with both option" do
        it "returns case contacts filtered by contact made option" do
          case_contact_1 = create(:case_contact, {miles_driven: 50, want_driving_reimbursement: true})
          case_contact_2 = create(:case_contact, {miles_driven: 50, want_driving_reimbursement: false})

          expect(CaseContact.want_driving_reimbursement("")).to contain_exactly(case_contact_1, case_contact_2)
        end
      end

      context "with yes option" do
        it "returns case contacts filtered by contact made option" do
          case_contact = create(:case_contact, {miles_driven: 50, want_driving_reimbursement: true})
          build_stubbed(:case_contact, {miles_driven: 50, want_driving_reimbursement: false})

          expect(CaseContact.want_driving_reimbursement(true)).to contain_exactly(case_contact)
        end
      end

      context "with no option" do
        it "returns case contacts filtered by contact made option" do
          build_stubbed(:case_contact, {miles_driven: 50, want_driving_reimbursement: true})
          case_contact = create(:case_contact, {miles_driven: 50, want_driving_reimbursement: false})

          expect(CaseContact.want_driving_reimbursement(false)).to contain_exactly(case_contact)
        end
      end
    end

    describe ".contact_medium" do
      subject(:contact_medium) { described_class.contact_medium(medium_type) }

      let!(:case_contacts) do
        [
          create(:case_contact, medium_type: "in-person"),
          create(:case_contact, medium_type: "letter")
        ]
      end

      describe "with specified medium parameter" do
        let(:medium_type) { "in-person" }

        it { is_expected.to contain_exactly case_contacts.first }
      end

      describe "without specified medium parameter" do
        let(:medium_type) { nil }

        it { is_expected.to match_array(case_contacts) }
      end
    end

    describe ".sorted_by" do
      subject(:sorted_by) { described_class.sorted_by(sort_option) }

      context "without sort option" do
        let(:sort_option) { nil }

        it { expect { sorted_by }.to raise_error(ArgumentError, "Invalid sort option: nil") }
      end

      context "with invalid sort option" do
        let(:sort_option) { "1254645" }

        it { expect { sorted_by }.to raise_error(ArgumentError, "Invalid sort option: \"1254645\"") }
      end

      context "with valid sort option" do
        context "with occurred_at option" do
          let(:sort_option) { "occurred_at_#{direction}" }

          let!(:case_contacts) do
            [
              create(:case_contact, occurred_at: Time.zone.today - 3),
              create(:case_contact, occurred_at: Time.zone.today - 1),
              create(:case_contact, occurred_at: Time.zone.today - 2)
            ]
          end

          context "when sorting by ascending order" do
            let(:direction) { "asc" }

            it { is_expected.to contain_exactly(case_contacts[0], case_contacts[2], case_contacts[1]) }
          end

          context "when sorting by descending order" do
            let(:direction) { "desc" }

            it { is_expected.to contain_exactly(case_contacts[1], case_contacts[2], case_contacts[0]) }
          end
        end

        context "with contact_type option" do
          let(:sort_option) { "contact_type_#{direction}" }

          let(:group) { create(:contact_type_group) }

          let(:contact_types) do
            [
              create(:contact_type, name: "Supervisor", contact_type_group: group),
              create(:contact_type, name: "Parent", contact_type_group: group),
              create(:contact_type, name: "Youth", contact_type_group: group)
            ]
          end

          let!(:case_contacts) do
            contact_types.map do |contact_type|
              create(:case_contact, contact_types: [contact_type])
            end
          end

          context "when sorting by ascending order" do
            let(:direction) { "asc" }

            it { is_expected.to contain_exactly(case_contacts[1], case_contacts[0], case_contacts[2]) }
          end

          context "when sorting by descending order" do
            let(:direction) { "desc" }

            it { is_expected.to contain_exactly(case_contacts[2], case_contacts[0], case_contacts[1]) }
          end
        end

        context "with medium_type option" do
          let(:sort_option) { "contact_type_#{direction}" }

          let!(:case_contacts) do
            [
              create(:case_contact, medium_type: "in-person"),
              create(:case_contact, medium_type: "text/email"),
              create(:case_contact, medium_type: "letter")
            ]
          end

          context "when sorting by ascending order" do
            let(:direction) { "asc" }

            it { is_expected.to contain_exactly(case_contacts[0], case_contacts[2], case_contacts[1]) }
          end

          context "when sorting by descending order" do
            let(:direction) { "desc" }

            it { is_expected.to contain_exactly(case_contacts[1], case_contacts[2], case_contacts[0]) }
          end
        end

        context "with want_driving_reimbursement option" do
          let(:sort_option) { "want_driving_reimbursement_#{direction}" }

          let!(:case_contacts) do
            [
              create(:case_contact, miles_driven: 1, want_driving_reimbursement: true),
              create(:case_contact, miles_driven: 1, want_driving_reimbursement: false)
            ]
          end

          context "when sorting by ascending order" do
            let(:direction) { "asc" }

            it { is_expected.to contain_exactly(case_contacts[0], case_contacts[1]) }
          end

          context "when sorting by descending order" do
            let(:direction) { "desc" }

            it { is_expected.to contain_exactly(case_contacts[1], case_contacts[0]) }
          end
        end

        context "with contact_made option" do
          let(:sort_option) { "contact_made_#{direction}" }

          let!(:case_contacts) do
            [
              create(:case_contact, contact_made: true),
              create(:case_contact, contact_made: false)
            ]
          end

          context "when sorting by ascending order" do
            let(:direction) { "asc" }

            it { is_expected.to contain_exactly(case_contacts[1], case_contacts[0]) }
          end

          context "when sorting by descending order" do
            let(:direction) { "desc" }

            it { is_expected.to contain_exactly(case_contacts[0], case_contacts[1]) }
          end
        end
      end
    end

    describe ".with_casa_case" do
      let!(:casa_case) { create(:casa_case) }
      let!(:case_contacts) { create_list(:case_contact, 3, casa_case: casa_case) }

      before { create_list(:case_contact, 3) }

      context "when parameter is nil" do
        it "returns all casa cases" do
          expect(described_class.with_casa_case(nil)).to eq(CaseContact.all)
        end
      end

      context "when parameter is not nil" do
        it "returns contacts with the given casa case ids" do
          expect(described_class.with_casa_case(casa_case.id)).to match_array(case_contacts)
        end
      end
    end

    describe ".used_create_another" do
      subject { described_class.used_create_another }

      let!(:scope_case_contact) { create(:case_contact, metadata: {"create_another" => true}) }
      let!(:false_case_contact) { create(:case_contact, metadata: {"create_another" => false}) }
      let!(:empty_meta_case_contact) { create(:case_contact) }

      it "returns only the case contacts with the metadata key 'create_another' set to true" do
        expect(subject).to include(scope_case_contact)
        expect(subject).not_to include(false_case_contact)
        expect(subject).not_to include(empty_meta_case_contact)
      end
    end
  end

  describe "#contact_groups_with_types" do
    it "returns the groups with their associated case types" do
      group1 = build(:contact_type_group, name: "Family")
      group2 = build(:contact_type_group, name: "Health")
      contact_type1 = build(:contact_type, contact_type_group: group1, name: "Parent")
      contact_type2 = build(:contact_type, contact_type_group: group2, name: "Medical Professional")
      contact_type3 = build(:contact_type, contact_type_group: group2, name: "Other Therapist")
      case_contact_types = [contact_type1, contact_type2, contact_type3]
      case_contact = create(:case_contact)
      case_contact.contact_types = case_contact_types

      groups_with_types = case_contact.contact_groups_with_types

      expect(groups_with_types.keys).to contain_exactly("Family", "Health")
      expect(groups_with_types["Family"]).to contain_exactly("Parent")
      expect(groups_with_types["Health"]).to contain_exactly("Medical Professional", "Other Therapist")
    end
  end

  describe "#requested_followup" do
    context "no followup exists in requested status" do
      it "returns nil" do
        case_contact = build_stubbed(:case_contact)
        expect(case_contact.requested_followup).to be_nil
      end
    end

    context "a followup exists in requested status" do
      it "returns nil" do
        case_contact = build_stubbed(:case_contact)
        followup = create(:followup, case_contact: case_contact)

        expect(case_contact.requested_followup).to eq(followup)
      end
    end
  end

  describe "reimbursement amount" do
    let(:case_contact) { build(:case_contact, :wants_reimbursement) }

    describe "when casa org has nil mileage_rate_for_given_date" do
      it "is nil" do
        expect(case_contact.casa_case.casa_org.mileage_rate_for_given_date(case_contact.occurred_at.to_datetime)).to be_nil
        expect(case_contact.reimbursement_amount).to be_nil
      end
    end

    describe "when casa org has value for mileage_rate_for_given_date" do
      let!(:mileage_rate) { create(:mileage_rate, casa_org: case_contact.casa_case.casa_org, effective_date: 3.days.ago, amount: 5.50) }

      it "is multiple of miles driven and mileage rate" do
        expect(case_contact.reimbursement_amount).to eq 2508
      end
    end
  end

  describe "#should_send_reimbursement_email?" do
    let(:supervisor) { create(:supervisor, receive_reimbursement_email: true) }
    let(:volunteer) { create(:volunteer, supervisor: supervisor) }
    let(:casa_case) { create(:casa_case) }
    let(:case_contact) { build(:case_contact, :wants_reimbursement, casa_case: casa_case, creator: volunteer) }

    it "returns true if wants reimbursement, reimbursement changed, and has active supervisor" do
      expect(case_contact.want_driving_reimbursement_changed?).to be true
      expect(case_contact.should_send_reimbursement_email?).to be true
    end

    it "returns false if doesn't want reimbursement" do
      case_contact.want_driving_reimbursement = false
      expect(case_contact.should_send_reimbursement_email?).to be false
    end

    it "returns false if creator doesn't have supervisor" do
      volunteer.supervisor_volunteer = nil
      expect(case_contact.supervisor.blank?).to be true
      expect(case_contact.should_send_reimbursement_email?).to be false
    end

    it "returns false if creator's supervisor is inactive" do
      supervisor.update!(active: false)
      expect(case_contact.should_send_reimbursement_email?).to be false
    end
  end

  describe "volunteer assignment" do
    let(:casa_org) { create(:casa_org) }
    let(:admin) { create(:casa_admin, casa_org: casa_org) }
    let(:supervisor) { create(:supervisor, casa_org: casa_org) }
    let(:volunteer) { create(:volunteer, supervisor: supervisor, casa_org: casa_org) }
    let(:casa_case) { create(:casa_case, casa_org: casa_org) }
    let(:case_contact) { build(:case_contact, casa_case: casa_case, creator: creator) }

    context "when creator is volunteer" do
      let(:creator) { volunteer }

      it "creator is the volunteer" do
        expect(case_contact.volunteer).to eq volunteer
      end

      it "enables address field" do
        expect(case_contact.address_field_disabled?).to be false
      end
    end

    context "when creator is admin" do
      let(:creator) { admin }

      context "when casa case has one volunteer assigned" do
        let!(:contact_assignment) { create(:case_assignment, volunteer: volunteer, casa_case: casa_case) }

        it "volunteer is the assigned volunteer" do
          expect(case_contact.volunteer).to eq volunteer
        end

        it "enables address field" do
          expect(case_contact.address_field_disabled?).to be false
        end
      end

      context "when casa case has no volunteers assigned" do
        it "volunteer is nil" do
          expect(case_contact.volunteer).to be_nil
        end

        it "disbales address field" do
          expect(case_contact.address_field_disabled?).to be true
        end
      end

      context "when casa case has more than 1 volunteer assigned" do
        let(:other_volunteer) { create(:volunteer, casa_org: casa_org) }
        let!(:contact_assignments) {
          [
            create(:case_assignment, volunteer: volunteer, casa_case: casa_case),
            create(:case_assignment, volunteer: other_volunteer, casa_case: casa_case)
          ]
        }

        it "needs the editor to choose which volunteer" do
          expect(case_contact.needs_reimbursement_volunteer_choice?).to be true
        end

        it "offers the picker instead of disabling the address field" do
          expect(case_contact.address_field_disabled?).to be false
        end

        it "resolves the volunteer to the one chosen on the form" do
          expect(case_contact.volunteer).to be_nil
          case_contact.reimbursement_volunteer_id = other_volunteer.id
          expect(case_contact.volunteer).to eq other_volunteer
        end

        it "requires a choice when reimbursement is wanted" do
          case_contact.want_driving_reimbursement = true
          case_contact.valid?
          expect(case_contact.errors[:reimbursement_volunteer_id]).to be_present
        end
      end
    end
  end

  describe "organization-aware date validation and normalization" do
    let(:org_time_zone) { "America/Los_Angeles" }
    let(:candidate_date) { nil }
    let(:casa_org) { create(:casa_org, time_zone: org_time_zone) }
    let(:casa_case) { create(:casa_case, casa_org: casa_org) }
    let(:creator) { create(:user, casa_org: casa_org) }

    subject(:case_contact) do
      build(:case_contact, casa_case: casa_case, creator: creator, occurred_at: candidate_date)
    end

    context "when organization is in America/Los_Angeles (UTC-8)" do
      let(:org_time_zone) { "America/Los_Angeles" }

      # Frozen local time: 2026-11-24 20:00:00 PST (next day 04:00:00 in UTC)
      around do |example|
        Time.use_zone("America/Los_Angeles") do
          travel_to Time.find_zone("America/Los_Angeles").local(2026, 11, 24, 20, 0, 0) do
            example.run
          end
        end
      end

      context "with today's local date at 00:01" do
        let(:candidate_date) { Time.find_zone("America/Los_Angeles").local(2026, 11, 24, 0, 1, 0) }

        it { is_expected.to be_valid }
      end

      context "with today's local date at 23:59" do
        let(:candidate_date) { Time.find_zone("America/Los_Angeles").local(2026, 11, 24, 23, 59, 0) }

        it { is_expected.to be_valid }
      end

      context "with today's form-submitted date string" do
        let(:candidate_date) { "2026-11-24" }

        it { is_expected.to be_valid }
      end

      context "with tomorrow's local date at 00:01" do
        let(:candidate_date) { Time.find_zone("America/Los_Angeles").local(2026, 11, 25, 0, 1, 0) }

        it "is invalid with error on :occurred_at" do
          expect(case_contact).not_to be_valid
          expect(case_contact.errors[:occurred_at]).to eq(["can't be in the future"])
        end
      end

      context "with tomorrow's form-submitted date string" do
        let(:candidate_date) { "2026-11-25" }

        it "rejects tomorrow, fixing legacy + 1.day workaround" do
          expect(case_contact).not_to be_valid
          expect(case_contact.errors[:occurred_at]).to eq(["can't be in the future"])
        end
      end

      context "when draft case contact has nil occurred_at" do
        let(:candidate_date) { nil }

        it "preserves allow_nil for drafts without raising errors" do
          contact = build(:case_contact, :started_status, casa_case: casa_case, creator: creator, occurred_at: nil)
          expect(contact).to be_valid
          expect(contact.occurred_at).to be_nil
        end
      end
    end

    context "when organization is in Asia/Kolkata (UTC+5:30)" do
      let(:org_time_zone) { "Asia/Kolkata" }

      # Frozen local time: 2026-11-25 02:30:00 IST (previous day 21:00:00 in UTC)
      around do |example|
        Time.use_zone("Asia/Kolkata") do
          travel_to Time.find_zone("Asia/Kolkata").local(2026, 11, 25, 2, 30, 0) do
            example.run
          end
        end
      end

      it "accepts today's local date (2026-11-25) even though UTC is on 2026-11-24" do
        case_contact.occurred_at = "2026-11-25"
        expect(case_contact).to be_valid
      end

      it "rejects tomorrow's local date (2026-11-26)" do
        case_contact.occurred_at = "2026-11-26"
        expect(case_contact).not_to be_valid
        expect(case_contact.errors[:occurred_at]).to eq(["can't be in the future"])
      end
    end

    context "when organization is in Asia/Tokyo (UTC+9)" do
      let(:org_time_zone) { "Asia/Tokyo" }

      # Frozen local time: 2026-11-25 00:05:00 JST (previous day 15:05:00 in UTC)
      around do |example|
        Time.use_zone("Asia/Tokyo") do
          travel_to Time.find_zone("Asia/Tokyo").local(2026, 11, 25, 0, 5, 0) do
            example.run
          end
        end
      end

      it "accepts today's date in Tokyo" do
        case_contact.occurred_at = "2026-11-25"
        expect(case_contact).to be_valid
      end

      it "rejects tomorrow's date in Tokyo" do
        case_contact.occurred_at = "2026-11-26"
        expect(case_contact).not_to be_valid
        expect(case_contact.errors[:occurred_at]).to eq(["can't be in the future"])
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
      let(:case_tokyo) { create(:casa_case, casa_org: org_tokyo) }
      let(:case_la) { create(:casa_case, casa_org: org_la) }
      let(:user_tokyo) { create(:user, casa_org: org_tokyo) }
      let(:user_la) { create(:user, casa_org: org_la) }
      let(:candidate_date) { "2026-11-25" }

      it "accepts 2026-11-25 for Tokyo (today) and rejects it for LA (tomorrow)" do
        contact_tokyo = build(:case_contact, casa_case: case_tokyo, creator: user_tokyo, occurred_at: Time.find_zone("Asia/Tokyo").local(2026, 11, 25))
        contact_la = build(:case_contact, casa_case: case_la, creator: user_la, occurred_at: Time.find_zone("America/Los_Angeles").local(2026, 11, 25))

        expect(contact_tokyo).to be_valid
        expect(contact_la).not_to be_valid
        expect(contact_la.errors[:occurred_at]).to eq(["can't be in the future"])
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
        contact = build(:case_contact, casa_case: casa_case, creator: creator, occurred_at: "2026-11-24")
        expect(contact).to be_valid
      end

      it "respects explicit UTC context when organization association is missing" do
        contact = build(:case_contact, casa_case: nil, creator: nil, occurred_at: Date.new(2026, 11, 24))
        contact.valid?
        expect(contact.errors[:occurred_at]).to be_empty

        contact.occurred_at = Date.new(2026, 11, 25)
        contact.valid?
        expect(contact.errors[:occurred_at]).to eq(["can't be in the future"])
      end
    end

    context "when organization association is missing" do
      subject(:unassociated_contact) { build(:case_contact, casa_case: nil, creator: nil, occurred_at: Date.current) }

      it "safely falls back without raising NoMethodError" do
        expect { unassociated_contact.valid? }.not_to raise_error
      end
    end

    context "when organization has nil or invalid timezone" do
      let(:casa_org) { build_stubbed(:casa_org, time_zone: nil) }
      let(:creator) { build_stubbed(:user, casa_org: casa_org) }
      let(:casa_case) { build_stubbed(:casa_case, casa_org: casa_org) }

      it "falls back to America/New_York via time_zone_object" do
        expect(case_contact.organization_time_zone.name).to eq("America/New_York")
      end
    end

    describe "date-only assignment, persistence, and reload behavior" do
      let(:org_time_zone) { "America/Los_Angeles" }

      # Frozen local time: 2026-11-24 14:00:00 PST (2026-11-24 22:00:00 UTC)
      around do |example|
        Time.use_zone("UTC") do
          travel_to Time.find_zone("America/Los_Angeles").local(2026, 11, 24, 14, 0, 0) do
            example.run
          end
        end
      end

      it "rejects tomorrow's date-only string ('2026-11-25') in LA even when active zone is UTC" do
        contact = build(:case_contact, casa_case: casa_case, creator: creator, occurred_at: "2026-11-25")

        expect(contact).not_to be_valid
        expect(contact.errors[:occurred_at]).to eq(["can't be in the future"])
      end

      it "accepts today's date-only string ('2026-11-24') under UTC, persists, and reloads in LA without drift" do
        contact = create(:case_contact, casa_case: casa_case, creator: creator, occurred_at: "2026-11-24")
        reloaded = CaseContact.find(contact.id)

        expect(reloaded.occurred_at.in_time_zone(casa_org.time_zone_object).to_date).to eq(Date.new(2026, 11, 24))
        expect(reloaded.occurred_at.in_time_zone(casa_org.time_zone_object).hour).to eq(0)
        expect(reloaded.occurred_at.in_time_zone(casa_org.time_zone_object).min).to eq(0)
      end

      it "normalizes exact-midnight date-only values assigned under UTC to organization midnight" do
        contact = create(:case_contact, casa_case: casa_case, creator: creator, occurred_at: Date.new(2026, 11, 20))
        reloaded = CaseContact.find(contact.id)

        expect(reloaded.occurred_at.in_time_zone(casa_org.time_zone_object).to_date).to eq(Date.new(2026, 11, 20))
        expect(reloaded.occurred_at.in_time_zone(casa_org.time_zone_object).hour).to eq(0)
        expect(reloaded.occurred_at.in_time_zone(casa_org.time_zone_object).min).to eq(0)
      end

      it "does not reinterpret existing persisted records on reload" do
        timestamp = Time.utc(2026, 11, 20, 0, 0, 0)
        contact = create(:case_contact, casa_case: casa_case, creator: creator, occurred_at: Date.new(2026, 11, 20))
        contact.update_columns(occurred_at: timestamp)

        reloaded = CaseContact.find(contact.id)
        reloaded.valid?

        expect(reloaded.occurred_at).to eq(timestamp)
      end

      it "preserves non-midnight timestamps untouched" do
        timestamp = Time.utc(2026, 11, 20, 14, 30, 45)
        contact = create(:case_contact, casa_case: casa_case, creator: creator, occurred_at: timestamp)
        reloaded = CaseContact.find(contact.id)

        expect(reloaded.occurred_at).to eq(timestamp)
      end

      it "preserves midnight timestamps with non-zero nanoseconds untouched" do
        timestamp_with_nsec = Time.utc(2026, 11, 20, 0, 0, 0, 500)
        contact = build(:case_contact, casa_case: casa_case, creator: creator, occurred_at: timestamp_with_nsec)
        contact.valid?

        expect(contact.occurred_at.nsec).to be > 0
      end
    end
  end
end
