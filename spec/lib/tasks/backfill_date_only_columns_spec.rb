require "rails_helper"
require "rake"

RSpec.describe "backfill:date_only_columns", type: :task do
  before :all do
    Rake.application.rake_require("tasks/backfill_date_only_columns")
    Rake::Task.define_task(:environment)
  end

  before do
    Rake::Task["backfill:date_only_columns"].reenable
  end

  describe "dual-write callbacks" do
    it "syncs court_dates date_on and court_report_due_on on create and update" do
      cd = create(:court_date, date: Time.utc(2026, 12, 15, 0, 0, 0))
      expect(cd.reload.date_on).to eq(Date.new(2026, 12, 15))
      expect(cd.court_report_due_on).to eq(cd.court_report_due_date.to_date)

      cd.update!(date: Time.utc(2026, 12, 20, 0, 0, 0), court_report_due_date: nil)
      expect(cd.reload.date_on).to eq(Date.new(2026, 12, 20))
      expect(cd.court_report_due_on).to eq(Date.new(2026, 11, 29))
    end

    it "syncs learning_hours occurred_on on create and update" do
      lh = create(:learning_hour, occurred_at: Time.utc(2026, 11, 20, 0, 0, 0))
      expect(lh.reload.occurred_on).to eq(Date.new(2026, 11, 20))

      lh.update!(occurred_at: Time.utc(2026, 11, 21, 0, 0, 0))
      expect(lh.reload.occurred_on).to eq(Date.new(2026, 11, 21))
    end

    it "syncs case_contacts occurred_on and preserves NULL" do
      cc = create(:case_contact, occurred_at: Time.utc(2026, 11, 10, 0, 0, 0))
      expect(cc.reload.occurred_on).to eq(Date.new(2026, 11, 10))

      draft = create(:case_contact, :started_status, occurred_at: nil)
      expect(draft.reload.occurred_on).to be_nil
    end

    it "syncs other_duties occurred_on on create and update" do
      od = create(:other_duty, occurred_at: Time.utc(2026, 11, 5, 0, 0, 0))
      expect(od.reload.occurred_on).to eq(Date.new(2026, 11, 5))

      od.update!(occurred_at: Time.utc(2026, 11, 6, 0, 0, 0))
      expect(od.reload.occurred_on).to eq(Date.new(2026, 11, 6))
    end
  end

  describe "rake backfill:date_only_columns" do
    it "backfills missing new date columns from UTC-midnight datetime values and is idempotent" do
      cd = create(:court_date, date: Time.utc(2026, 12, 15, 0, 0, 0), court_report_due_date: Time.utc(2026, 11, 24, 0, 0, 0))
      lh = create(:learning_hour, occurred_at: Time.utc(2026, 11, 20, 0, 0, 0))
      cc = create(:case_contact, occurred_at: Time.utc(2026, 11, 10, 0, 0, 0))
      od = create(:other_duty, occurred_at: Time.utc(2026, 11, 5, 0, 0, 0))

      CourtDate.where(id: cd.id).update_all(date_on: nil, court_report_due_on: nil)
      LearningHour.where(id: lh.id).update_all(occurred_on: nil)
      CaseContact.where(id: cc.id).update_all(occurred_on: nil)
      OtherDuty.where(id: od.id).update_all(occurred_on: nil)

      expect { Rake::Task["backfill:date_only_columns"].invoke }.to output(/complete/).to_stdout

      expect(cd.reload.date_on).to eq(Date.new(2026, 12, 15))
      expect(cd.court_report_due_on).to eq(Date.new(2026, 11, 24))
      expect(lh.reload.occurred_on).to eq(Date.new(2026, 11, 20))
      expect(cc.reload.occurred_on).to eq(Date.new(2026, 11, 10))
      expect(od.reload.occurred_on).to eq(Date.new(2026, 11, 5))

      # Idempotent rerun
      Rake::Task["backfill:date_only_columns"].reenable
      expect { Rake::Task["backfill:date_only_columns"].invoke }.to output(/total_updated=0/).to_stdout
    end

    it "aborts and reports non-midnight values without modifying rows" do
      lh = create(:learning_hour, occurred_at: Time.utc(2026, 11, 20, 14, 30, 0))
      LearningHour.where(id: lh.id).update_all(occurred_on: nil)

      expect { Rake::Task["backfill:date_only_columns"].invoke }.to raise_error(/non-midnight values detected.*learning_hours\.occurred_at: 1/m)
      expect(lh.reload.occurred_on).to be_nil
    end

    it "preserves NULL source values in nullable columns without modifying unrelated records" do
      draft_contact = create(:case_contact, :started_status, occurred_at: nil)
      cd = create(:court_date, date: Time.utc(2026, 12, 15, 0, 0, 0))
      CourtDate.where(id: cd.id).update_all(court_report_due_date: nil, court_report_due_on: nil)

      expect { Rake::Task["backfill:date_only_columns"].invoke }.to output(/total_updated=0/).to_stdout

      expect(draft_contact.reload.occurred_on).to be_nil
      expect(cd.reload.court_report_due_on).to be_nil
      expect(cd.date_on).to eq(Date.new(2026, 12, 15))
    end
  end
end
