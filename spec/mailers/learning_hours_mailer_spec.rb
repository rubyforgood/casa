require "rails_helper"

RSpec.describe LearningHoursMailer, type: :mailer do
  describe "#learning_hours_report_email" do
    let(:user) { create(:user) }
    let(:casa_org) { create(:casa_org, users: [user]) }
    let(:learning_hours) { [instance_double(LearningHour)] }
    let(:csv_data) { "dummy,csv,data" }

    before do
      allow(LearningHour).to receive(:where).and_return(learning_hours)
      allow(LearningHoursExportCsvService).to receive(:new).and_return(instance_double(LearningHoursExportCsvService, perform: csv_data))
    end

    it "sends the email to the provided user with correct subject and attachment" do
      travel_to Time.utc(2026, 1, 15, 12, 0, 0) do
        mail = LearningHoursMailer.learning_hours_report_email(user)

        expect(mail.to).to eq([user.email])

        expected_subject = "Learning Hours Report for January, 2026."
        expect(mail.subject).to eq(expected_subject)

        expect(mail.attachments.first.filename).to eq("learning-hours-report-2026-01-15.csv")
        expect(mail.attachments.first.body.raw_source).to eq(csv_data)
      end
    end
  end

  describe "organization-aware reporting period and CSV formatting" do
    it "uses organization-local month boundaries in Asia/Tokyo when running under UTC" do
      tokyo_org = create(:casa_org, time_zone: "Asia/Tokyo")
      tokyo_zone = ActiveSupport::TimeZone["Asia/Tokyo"]
      admin = create(:casa_admin, casa_org: tokyo_org)
      volunteer = create(:volunteer, casa_org: tokyo_org)
      topic_type = create(:learning_hour_type)

      prev_month_entry = create(:learning_hour, user: volunteer, learning_hour_type: topic_type, name: "Dec Entry", occurred_at: tokyo_zone.local(2025, 12, 31, 23, 30, 0))
      jan_late_entry = create(:learning_hour, user: volunteer, learning_hour_type: topic_type, name: "Jan Late Entry", occurred_at: tokyo_zone.local(2026, 1, 31, 23, 30, 0))

      travel_to Time.utc(2025, 12, 31, 16, 0, 0) do # 2026-01-01 01:00 JST
        Time.use_zone("UTC") do
          mail = described_class.learning_hours_report_email(admin)

          expect(mail.subject).to eq("Learning Hours Report for January, 2026.")
          expect(mail.attachments.first.filename).to eq("learning-hours-report-2026-01-01.csv")

          csv_body = mail.attachments.first.body.raw_source
          expect(csv_body).to include(jan_late_entry.name)
          expect(csv_body).to include("2026-01-31")
          expect(csv_body).not_to include(prev_month_entry.name)
          expect(Time.zone.name).to eq("UTC")
        end
      end
    end

    it "formats CSV dates in America/Los_Angeles around UTC midnight and restores Time.zone on error" do
      la_org = create(:casa_org, time_zone: "America/Los_Angeles")
      la_zone = ActiveSupport::TimeZone["America/Los_Angeles"]
      admin = create(:casa_admin, casa_org: la_org)
      volunteer = create(:volunteer, casa_org: la_org)
      topic_type = create(:learning_hour_type)

      create(:learning_hour, user: volunteer, learning_hour_type: topic_type, name: "LA Evening", occurred_at: la_zone.local(2026, 1, 31, 18, 0, 0))

      travel_to Time.utc(2026, 2, 1, 2, 0, 0) do # 2026-01-31 18:00 PST
        Time.use_zone("UTC") do
          mail = described_class.learning_hours_report_email(admin)

          expect(mail.subject).to eq("Learning Hours Report for January, 2026.")
          expect(mail.attachments.first.filename).to eq("learning-hours-report-2026-01-31.csv")
          expect(mail.attachments.first.body.raw_source).to include("LA Evening")
          expect(mail.attachments.first.body.raw_source).to include("2026-01-31")
          expect(mail.attachments.first.body.raw_source).not_to include("2026-02-01")
          expect(Time.zone.name).to eq("UTC")

          allow(LearningHoursExportCsvService).to receive(:new).and_raise(StandardError, "boom")
          expect { described_class.learning_hours_report_email(admin).message }.to raise_error(StandardError, "boom")
          expect(Time.zone.name).to eq("UTC")
        end
      end
    end
  end
end
