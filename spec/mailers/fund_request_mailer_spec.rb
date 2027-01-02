require "rails_helper"

RSpec.describe FundRequestMailer, type: :mailer do
  let(:fund_request) { build(:fund_request) }
  let(:mail) { described_class.send_request(nil, fund_request) }

  it "sends email" do
    email_body = mail.body.encoded.squish
    expect(email_body).to include("Fund Request")
  end

  describe "organization-aware PDF attachment filename" do
    let(:submitter_name) { fund_request.submitter_email.split("@").first }

    before do
      allow(FdfInputsService).to receive(:new).and_return(
        instance_double(FdfInputsService, write_to_file: StringIO.new("%PDF-1.4"))
      )
    end

    it "uses America/Los_Angeles local date even when running under UTC" do
      la_org = create(:casa_org, time_zone: "America/Los_Angeles")
      la_user = create(:volunteer, casa_org: la_org)

      travel_to Time.utc(2026, 1, 16, 2, 0, 0) do # 2026-01-15 18:00 PST
        Time.use_zone("UTC") do
          email = described_class.send_request(la_user, fund_request)

          expect(email.attachments.first.filename).to eq("fund-request-2026-01-15-#{submitter_name}.pdf")
          expect(Time.zone.name).to eq("UTC")
        end
      end
    end

    it "uses Asia/Tokyo local date even when running under UTC and restores Time.zone on error" do
      tokyo_org = create(:casa_org, time_zone: "Asia/Tokyo")
      tokyo_user = create(:volunteer, casa_org: tokyo_org)

      travel_to Time.utc(2026, 1, 15, 16, 0, 0) do # 2026-01-16 01:00 JST
        Time.use_zone("UTC") do
          email = described_class.send_request(tokyo_user, fund_request)

          expect(email.attachments.first.filename).to eq("fund-request-2026-01-16-#{submitter_name}.pdf")
          expect(Time.zone.name).to eq("UTC")

          allow(FdfInputsService).to receive(:new).and_raise(StandardError, "pdf error")
          expect { described_class.send_request(tokyo_user, fund_request, false).message }.not_to raise_error
          expect(Time.zone.name).to eq("UTC")
        end
      end
    end
  end
end
