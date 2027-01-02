require "rails_helper"

RSpec.describe LearningHoursMailer, type: :mailer do
  describe "#learning_hours_report_email" do
    let(:casa_org) { create(:casa_org) }
    let(:admin) { create(:casa_admin, casa_org: casa_org) }
    let(:volunteer) { create(:volunteer, casa_org: casa_org) }
    let(:mail) { LearningHoursMailer.learning_hours_report_email(admin) }
    let(:csv) { mail.attachments.first.body.decoded }

    # The rake task sends on the 1st; January also covers the year boundary.
    before { travel_to Time.zone.local(2027, 1, 1, 11) }

    def log_hours(name, occurred_at, user: volunteer)
      create(:learning_hour, user: user, name: name, occurred_at: occurred_at)
    end

    it "is addressed to the user and names the previous month" do
      expect(mail.to).to eq([admin.email])
      expect(mail.subject).to eq("Learning Hours Report for December, 2026.")
      expect(mail.attachments.first.filename).to eq("learning-hours-report-2026-12.csv")
      expect(mail.html_part.body.decoded).to include("December 2026")
    end

    it "includes only the previous month's learning hours" do
      log_hours("First moment of December", Time.zone.local(2026, 12, 1))
      log_hours("Last evening of December", Time.zone.local(2026, 12, 31, 23, 30))
      log_hours("November course", Time.zone.local(2026, 11, 30, 23, 30))
      log_hours("January course", Time.zone.local(2027, 1, 1))

      expect(csv).to include("First moment of December", "Last evening of December")
      expect(csv).not_to include("November course", "January course")
    end

    it "excludes learning hours from other organizations" do
      outsider = create(:volunteer, casa_org: create(:casa_org))
      log_hours("Other org course", Time.zone.local(2026, 12, 15), user: outsider)

      expect(csv).not_to include("Other org course")
    end
  end
end
