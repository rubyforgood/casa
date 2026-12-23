require "rails_helper"

RSpec.describe MetricsReport do
  describe ".clamp_range" do
    it "accepts the allowed presets" do
      expect(described_class.clamp_range("3")).to eq(3)
      expect(described_class.clamp_range(6)).to eq(6)
      expect(described_class.clamp_range("12")).to eq(12)
    end

    it "falls back to 12 months for anything else" do
      expect(described_class.clamp_range("999")).to eq(12)
      expect(described_class.clamp_range(nil)).to eq(12)
      expect(described_class.clamp_range("")).to eq(12)
    end
  end

  describe "org scoping (multi-tenancy)" do
    let(:org_a) { create(:casa_org) }
    let(:org_b) { create(:casa_org) }
    let(:vol_a) { create(:volunteer, casa_org: org_a) }
    let(:vol_b) { create(:volunteer, casa_org: org_b) }

    before do
      3.times { create(:case_contact, :active, casa_case: create(:casa_case, casa_org: org_a), creator: vol_a, created_at: Time.current, notes: "note") }
      create(:case_contact, :active, casa_case: create(:casa_case, casa_org: org_b), creator: vol_b, created_at: Time.current, notes: "note")
    end

    it "counts every chapter's contacts when unscoped" do
      expect(described_class.new.monthly_case_contacts(3)[:series][0][:data].last).to eq(4)
    end

    it "counts only the given chapter's contacts when scoped" do
      expect(described_class.new(casa_org: org_a).monthly_case_contacts(3)[:series][0][:data].last).to eq(3)
      expect(described_class.new(casa_org: org_b).monthly_case_contacts(3)[:series][0][:data].last).to eq(1)
    end

    it "does not leak another chapter's contacts into the heatmap" do
      expect(described_class.new(casa_org: org_a).contact_creation_heatmap(3)[:max]).to eq(3)
      expect(described_class.new(casa_org: org_b).contact_creation_heatmap(3)[:max]).to eq(1)
    end
  end

  describe "#contact_creation_heatmap time zones" do
    let(:org) { create(:casa_org, time_zone: "America/Los_Angeles") }
    let(:kase) { create(:casa_case, casa_org: org) }
    # Grid keys are [day of week, hour], with Sunday as day 0.
    let(:wednesday) { 3 }
    let(:thursday) { 4 }

    before { travel_to Time.utc(2026, 8, 15, 12) }

    def log_contact(utc_time)
      create(:case_contact, :active, casa_case: kase, created_at: utc_time)
    end

    def grid(casa_org)
      described_class.new(casa_org: casa_org).contact_creation_heatmap(12)[:grid]
    end

    it "uses the chapter's zone in standard time, moving the contact back a day" do
      log_contact(Time.utc(2026, 1, 15, 1, 30)) # Thursday 01:30 UTC

      expect(grid(org)).to eq([wednesday, 17] => 1) # PST, UTC-8
    end

    it "uses the chapter's zone in daylight saving time" do
      log_contact(Time.utc(2026, 7, 16, 1, 30)) # Thursday 01:30 UTC

      expect(grid(org)).to eq([wednesday, 18] => 1) # PDT, UTC-7
    end

    it "uses Eastern time for the platform-wide report, whatever the chapter's zone" do
      log_contact(Time.utc(2026, 1, 15, 1, 30))
      log_contact(Time.utc(2026, 7, 16, 1, 30))

      expect(grid(nil)).to eq([wednesday, 20] => 1, [wednesday, 21] => 1) # EST, then EDT
    end

    it "keeps the day when the local time does not cross midnight" do
      log_contact(Time.utc(2026, 7, 16, 18, 0))

      expect(grid(org)).to eq([thursday, 11] => 1)
    end

    it "reports which zone it used" do
      expect(described_class.new(casa_org: org).contact_creation_heatmap(3)[:time_zone]).to eq("America/Los_Angeles")
      expect(described_class.new.contact_creation_heatmap(3)[:time_zone]).to eq("America/New_York")
    end
  end

  describe "#contacts_this_month / #contacts_previous_month" do
    let(:org) { create(:casa_org) }
    let(:kase) { create(:casa_case, casa_org: org) }

    it "counts contacts by created_at within each calendar month, scoped to the org" do
      create(:case_contact, :active, casa_case: kase, created_at: Time.current.beginning_of_month + 1.day)
      create(:case_contact, :active, casa_case: kase, created_at: 1.month.ago.beginning_of_month + 1.day)
      # another chapter, this month -- must not leak in
      create(:case_contact, :active, casa_case: create(:casa_case, casa_org: create(:casa_org)), created_at: Time.current.beginning_of_month + 1.day)

      report = described_class.new(casa_org: org)
      expect(report.contacts_this_month).to eq(1)
      expect(report.contacts_previous_month).to eq(1)
    end
  end

  describe "#monthly_active_users" do
    let(:org) { create(:casa_org) }

    it "counts distinct signed-in volunteers, scoped to the org" do
      in_org = create(:volunteer, casa_org: org)
      out_org = create(:volunteer, casa_org: create(:casa_org))
      create(:login_activity, user: in_org, success: true, created_at: Time.current)
      create(:login_activity, user: out_org, success: true, created_at: Time.current)

      expect(described_class.new(casa_org: org).monthly_active_users(3)[:series][0][:data].last).to eq(1)
      expect(described_class.new.monthly_active_users(3)[:series][0][:data].last).to eq(2)
    end

    it "preserves 12-month active user metric counts after pruning older records" do
      volunteer = create(:volunteer, casa_org: org)
      admin = create(:casa_admin, casa_org: org)

      create(:login_activity, user: volunteer, success: true, created_at: Time.current)
      create(:login_activity, user: volunteer, success: true, created_at: 6.months.ago)
      create(:login_activity, user: admin, success: true, created_at: 11.months.ago)
      create(:login_activity, user: volunteer, success: true, created_at: 14.months.ago)

      report = described_class.new(casa_org: org)
      before_prune = report.monthly_active_users(12)

      expect {
        PruneLoginActivitiesService.new.perform
      }.to change(LoginActivity, :count).by(-1)

      after_prune = report.monthly_active_users(12)
      expect(after_prune).to eq(before_prune)
    end
  end
end
