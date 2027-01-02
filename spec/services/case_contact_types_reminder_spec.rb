require "rails_helper"
require "support/stubbed_requests/webmock_helper"

RSpec.describe CaseContactTypesReminder do
  let!(:casa_org) do
    create(
      :casa_org,
      twilio_enabled: true,
      twilio_phone_number: "+15555555555",
      twilio_account_sid: "articuno34",
      twilio_api_key_sid: "Aladdin",
      twilio_api_key_secret: "open sesame"
    )
  end
  let!(:volunteer) do
    create(
      :volunteer,
      casa_org_id: casa_org.id,
      phone_number: "+12222222222",
      receive_sms_notifications: true
    )
  end
  let!(:contact_type) { create(:contact_type, name: "test") }
  let!(:case_contact) do
    create(
      :case_contact,
      creator: volunteer,
      contact_types: [contact_type],
      occurred_at: 4.months.ago
    )
  end

  before do
    WebMockHelper.twilio_success_stub
    WebMockHelper.twilio_success_stub_messages_60_days
    WebMockHelper.short_io_stub_localhost
  end

  context "volunteer with uncontacted contact types, sms notifications on, and no reminder in last quarter" do
    it "sends sms reminder" do
      responses = CaseContactTypesReminder.new.send!
      expect(responses.count).to eq 1
      expect(responses[0][:messages][0].body).to include CaseContactTypesReminder::FIRST_MESSAGE.strip
      expect(responses[0][:messages][1].body).to include contact_type.name
      expect(responses[0][:messages][2].body).to match CaseContactTypesReminder::THIRD_MESSAGE + "https://42ni.short.gy/jzTwdF"
    end
  end

  context "contact types belonging to another organization" do
    it "leaves them out of the sms reminder" do
      other_group = create(:contact_type_group, casa_org: create(:casa_org))
      create(:contact_type, name: "other org type", contact_type_group: other_group)

      CaseContactTypesReminder.new.send!

      messages_url = "https://api.twilio.com/2010-04-01/Accounts/articuno34/Messages.json"
      expect(a_request(:post, messages_url).with { |request| URI.decode_www_form(request.body).to_h["Body"] == "• test" })
        .to have_been_made.once
      expect(a_request(:post, messages_url).with { |request| URI.decode_www_form(request.body).to_h["Body"].include?("other org type") })
        .not_to have_been_made
    end
  end

  context "volunteer with contacted contact types within last 60 days, sms notifications on, and no reminder in last quarter" do
    it "does not send sms reminder" do
      CaseContact.update_all(occurred_at: 1.months.ago)
      responses = CaseContactTypesReminder.new.send!
      expect(responses.count).to match 0
    end
  end

  context "volunteer with uncontacted contact types, sms notifications off, and no reminder in last quarter" do
    it "does not send sms reminder" do
      Volunteer.update_all(receive_sms_notifications: false)
      responses = CaseContactTypesReminder.new.send!
      expect(responses.count).to match 0
    end
  end

  context "volunteer with uncontacted contact types, sms notifications on, and reminder in last quarter" do
    it "does not send sms reminder" do
      create(:user_reminder_time, :case_contact_types)
      Volunteer.update_all(receive_sms_notifications: true)
      responses = CaseContactTypesReminder.new.send!
      expect(responses.count).to match 0
    end
  end

  context "volunteer with uncontacted contact types, sms notifications on, and reminder out of last quarter" do
    it "sends sms reminder" do
      create(:user_reminder_time, user: volunteer, case_contact_types: 4.months.ago)
      responses = CaseContactTypesReminder.new.send!
      expect(responses.count).to match 1
      expect(responses[0][:messages][0].body).to eq CaseContactTypesReminder::FIRST_MESSAGE.strip
      expect(responses[0][:messages][1].body).to include contact_type.name
      expect(responses[0][:messages][2].body).to match CaseContactTypesReminder::THIRD_MESSAGE + "https://42ni.short.gy/jzTwdF"
    end
  end

  context "when run twice and the volunteer has no reminder time yet" do
    it "sends sms reminder only the first time" do
      expect(CaseContactTypesReminder.new.send!.count).to eq 1
      expect(CaseContactTypesReminder.new.send!.count).to eq 0
    end
  end

  context "when the casa org does not have twilio enabled" do
    it "does not record a reminder" do
      casa_org.update!(twilio_enabled: false)
      CaseContactTypesReminder.new.send!
      expect(UserReminderTime.count).to eq 0
    end
  end

  context "when the volunteer is deactivated" do
    it "does not send sms reminder until the volunteer is active again" do
      volunteer.deactivate
      expect(CaseContactTypesReminder.new.send!.count).to eq 0

      volunteer.activate
      expect(CaseContactTypesReminder.new.send!.count).to eq 1
    end
  end
end
