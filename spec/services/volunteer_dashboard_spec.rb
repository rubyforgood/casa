require "rails_helper"

RSpec.describe VolunteerDashboard do
  subject(:dashboard) { described_class.new(volunteer) }

  let(:organization) { create(:casa_org) }
  let(:volunteer) { create(:volunteer, casa_org: organization) }

  around do |example|
    travel_to(Time.zone.local(2026, 11, 28, 12)) { example.run }
  end

  def active_case_for(assigned_volunteer = volunteer)
    casa_case = create(:casa_case, :active, casa_org: organization)
    create(:case_assignment, volunteer: assigned_volunteer, casa_case: casa_case, active: true)
    casa_case
  end

  describe "#cases" do
    it "returns only the volunteer's active cases with active assignments" do
      assigned = active_case_for
      inactive_case = create(:casa_case, :inactive, casa_org: organization)
      create(:case_assignment, volunteer: volunteer, casa_case: inactive_case)
      unassigned_case = create(:casa_case, :active, casa_org: organization)
      create(:case_assignment, :inactive, volunteer: volunteer, casa_case: unassigned_case)
      active_case_for(create(:volunteer, casa_org: organization))

      expect(dashboard.cases).to contain_exactly(assigned)
    end

    it "returns no cases for a volunteer without assignments" do
      expect(dashboard.cases).to eq([])
    end
  end

  describe "#rows" do
    [
      [5, true, :on_track],
      [14, true, :on_track],
      [15, true, :needs_contact],
      [nil, nil, :needs_contact],
      [1, false, :needs_contact]
    ].each do |days_ago, contact_made, status|
      it "reports #{status} with #{days_ago ? "a #{days_ago}-day-old contact (contact_made: #{contact_made})" : "no contact"}" do
        casa_case = active_case_for
        if days_ago
          create(:case_contact, creator: volunteer, casa_case: casa_case,
            contact_made: contact_made, occurred_at: days_ago.days.ago.to_date)
        end

        row = dashboard.rows.sole
        expect(row.casa_case).to eq(casa_case)
        expect(row.needs_contact?).to eq(status == :needs_contact)
        expect(row.status).to eq(status)
      end
    end

    it "uses the latest successful contact made by the volunteer" do
      casa_case = active_case_for
      create(:case_contact, creator: volunteer, casa_case: casa_case,
        contact_made: true, occurred_at: 5.days.ago.to_date)
      create(:case_contact, creator: volunteer, casa_case: casa_case,
        contact_made: true, occurred_at: 20.days.ago.to_date)
      create(:case_contact, creator: volunteer, casa_case: casa_case,
        contact_made: false, occurred_at: Date.current)

      expect(dashboard.rows.sole.last_contact_on.to_date).to eq(5.days.ago.to_date)
      expect(dashboard.rows.sole.status).to eq(:on_track)
    end

    it "ignores another volunteer's recent contact on the same case" do
      casa_case = active_case_for
      create(:case_contact, creator: volunteer, casa_case: casa_case,
        contact_made: true, occurred_at: 20.days.ago.to_date)
      other_volunteer = create(:volunteer, casa_org: organization)
      create(:case_contact, creator: other_volunteer, casa_case: casa_case,
        contact_made: true, occurred_at: Date.current)

      row = dashboard.rows.sole
      expect(row.last_contact_on.to_date).to eq(20.days.ago.to_date)
      expect(row).to be_needs_contact
      expect(row.status).to eq(:needs_contact)
    end

    it "sorts cases needing contact first and oldest contacts first within each group" do
      recent = active_case_for
      overdue = active_case_for
      older_recent = active_case_for
      older_overdue = active_case_for
      uncontacted = active_case_for
      [[recent, 2], [overdue, 20], [older_recent, 7], [older_overdue, 25]].each do |casa_case, days_ago|
        create(:case_contact, creator: volunteer, casa_case: casa_case,
          contact_made: true, occurred_at: days_ago.days.ago.to_date)
      end

      expect(dashboard.rows.map(&:casa_case)).to eq([uncontacted, older_overdue, overdue, older_recent, recent])
    end

    it "returns no rows for a volunteer without cases" do
      expect(dashboard.rows).to eq([])
    end
  end

  describe "#needs_attention" do
    it "returns only rows needing contact" do
      uncontacted = active_case_for
      overdue = active_case_for
      contacted = active_case_for
      create(:case_contact, creator: volunteer, casa_case: overdue,
        contact_made: true, occurred_at: 20.days.ago.to_date)
      create(:case_contact, creator: volunteer, casa_case: contacted,
        contact_made: true, occurred_at: Date.current)

      expect(dashboard.needs_attention.map(&:casa_case)).to contain_exactly(uncontacted, overdue)
    end

    it "returns no rows for a volunteer without cases" do
      expect(dashboard.needs_attention).to eq([])
    end
  end

  describe "#stats" do
    it "summarizes case counts and recent contact hours" do
      contacted = active_case_for
      active_case_for
      create(:case_contact, creator: volunteer, casa_case: contacted,
        contact_made: true, occurred_at: 5.days.ago.to_date, duration_minutes: 90)
      create(:case_contact, creator: volunteer, casa_case: contacted,
        contact_made: true, occurred_at: 31.days.ago.to_date, duration_minutes: 60)

      expect(dashboard.stats).to eq(cases: 2, needs_contact: 1,
        hours_label: Volunteer.format_hours_and_minutes(90))
      expect(dashboard.stats[:hours_label]).not_to eq("0h")
    end

    it "reports zero hours when assigned cases have no contacts" do
      active_case_for

      expect(dashboard.stats).to eq(cases: 1, needs_contact: 1, hours_label: "0h")
    end

    it "reports zero counts and hours for a volunteer without cases" do
      expect(dashboard.stats).to eq(cases: 0, needs_contact: 0, hours_label: "0h")
    end
  end

  describe VolunteerDashboard::Row do
    describe "#last_contact_label" do
      it "labels the last contact relative to today" do
        expect(described_class.new(last_contact_on: nil).last_contact_label).to eq("No contact logged")
        expect(described_class.new(last_contact_on: Date.current).last_contact_label).to eq("Today")
        expect(described_class.new(last_contact_on: Date.yesterday).last_contact_label).to eq("Yesterday")
        expect(described_class.new(last_contact_on: 5.days.ago.to_date).last_contact_label).to eq("5 days ago")
      end
    end
  end
end
